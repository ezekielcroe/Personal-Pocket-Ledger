//
//  AccountStore.swift
//  Pocket Ledger
//
//  Created by Zhi Zheng Yeo on 10/2/26.
//

import Foundation
import Combine
import SwiftUI

@MainActor
class AccountStore: ObservableObject {
    
    // MARK: - State
    @Published var accounts: [Account] = []
    @Published var accountGroups: [AccountGroup] = []
    @Published var isLoaded: Bool = false
    /// Set when the data on disk couldn't be read (for example while the
    /// device is locked). Nothing is loaded or saved until a retry works.
    @Published var loadProblem: String?
    /// A one-off message after damaged data was set aside or rebuilt.
    @Published var dataNotice: String?
    
    // MARK: - Book Management State
    @Published var availableBooks: [BookMetadata] = []
    @Published var activeBook: BookMetadata?
    
    // MARK: - Balance Cache
    // Pre-computed balances keyed by account/group ID.
    // Updated by recomputeBalances(using:) whenever accounts or transactions change.
    @Published var balances: [UUID: Decimal] = [:]
    @Published var groupBalances: [UUID: Decimal] = [:]
    
    // MARK: - Cross-Store Reference
    // Weak to avoid a retain cycle. Set by PocketLedgerApp on startup.
    weak var transactionStore: TransactionStore?
    
    // MARK: - Debounce
    private var saveTask: Task<Void, Never>?
    
    
    // =========================================================
    // MARK: - App Startup
    // =========================================================
    
    func loadBookIndex(transactionStore: TransactionStore) async {
        loadProblem = nil
        do {
            let index = try await readBookIndex()
            availableBooks = index.books
            
            let bookToLoad: BookMetadata
            if let lastID = index.lastActiveBookID,
               let lastBook = index.books.first(where: { $0.id == lastID }) {
                bookToLoad = lastBook
            } else if let firstBook = index.books.first {
                bookToLoad = firstBook
            } else {
                await createDefaultBook(transactionStore: transactionStore)
                return
            }
            
            await loadBookData(bookToLoad, transactionStore: transactionStore)
            
        } catch StorageService.FileError.fileNotFound {
            // First launch.
            await createDefaultBook(transactionStore: transactionStore)
        } catch {
            // Never start over here: that would replace the user's book list.
            loadProblem = Self.unreadableMessage
        }
    }
    
    static let unreadableMessage = "Pocket Ledger couldn't open your data. If your device is locked, unlock it and try again."
    
    /// The book list, rebuilt from the book files on disk if it's damaged.
    private func readBookIndex() async throws -> BookIndex {
        do {
            return try await StorageService.shared.load(BookIndex.self, from: BookFiles.indexFileName)
        } catch StorageService.FileError.undecodable {
            try await StorageService.shared.setAside(filename: BookFiles.indexFileName)
            let index = BookFiles.recoveredIndex(fromFileNames: await StorageService.shared.fileNames())
            guard !index.books.isEmpty else { throw StorageService.FileError.fileNotFound }
            try await BookFiles.saveIndex(index)
            dataNotice = "Your list of books was damaged, so it was rebuilt from the books found on this device. You may want to rename them in My Books."
            return index
        }
    }
    
    private func createDefaultBook(transactionStore: TransactionStore) async {
        let defaultBook = BookMetadata(name: "Personal")
        availableBooks = [defaultBook]
        activeBook = defaultBook
        transactionStore.activeBook = defaultBook
        
        saveBookIndex()
        
        initializeDefaultsIfNeeded()
        transactionStore.initializeDefaultsIfNeeded()
        
        save()
        transactionStore.save()
        
        isLoaded = true
    }
    
    
    // =========================================================
    // MARK: - Book CRUD
    // =========================================================

    func createBook(name: String, transactionStore: TransactionStore) {
        // Write the open book now: a debounced save would fire after the
        // switch and write to the new book instead.
        saveImmediately()
        transactionStore.saveImmediately()
        
        let newBook = BookMetadata(name: name.trimmedName)
        availableBooks.append(newBook)
        
        Task {
            await loadBookData(newBook, transactionStore: transactionStore)
            guard activeBook?.id == newBook.id else { return }
            transactionStore.initializeDefaultsIfNeeded()
            transactionStore.saveImmediately()
        }
    }
    
    func switchToBook(_ book: BookMetadata, transactionStore: TransactionStore) async {
        guard book.id != activeBook?.id else { return }
        
        saveImmediately()
        transactionStore.saveImmediately()
        
        await loadBookData(book, transactionStore: transactionStore)
    }
    
    func renameBook(_ book: BookMetadata, to newName: String) {
        guard let index = availableBooks.firstIndex(where: { $0.id == book.id }) else { return }
        
        availableBooks[index].name = newName.trimmedName
        
        if activeBook?.id == book.id {
            activeBook?.name = newName.trimmedName
        }
        
        saveBookIndex(syncing: book.id)
    }
    
    func deleteBook(_ book: BookMetadata, transactionStore: TransactionStore) {
        guard book.id != activeBook?.id else { return }
        
        availableBooks.removeAll { $0.id == book.id }
        saveBookIndex()
        CloudSyncController.shared.bookDeleted(book.id)
        NotificationManager.shared.updateReminders(for: [], bookID: book.id)
        
        Task {
            await BookFiles.delete(bookID: book.id)
        }
    }
    
    /// Empties the open book: accounts, groups, transactions, templates and
    /// their reminders, saved views and buckets. Categories go back to the
    /// starter set. The book itself and its name stay.
    func resetActiveBook(transactionStore: TransactionStore) {
        accounts = []
        accountGroups = []
        transactionStore.transactions = []
        transactionStore.templates = []
        transactionStore.insightPresets = []
        transactionStore.remarkBuckets = []
        transactionStore.categories = Category.starterSet
        recomputeBalances(using: [])
        if let bookID = activeBook?.id {
            NotificationManager.shared.updateReminders(for: [], bookID: bookID)
        }
        save()
        transactionStore.save()
    }
    
    // =========================================================
    // MARK: - Book Persistence (Private)
    // =========================================================
    
    private var bookIndex: BookIndex {
        BookIndex(books: availableBooks, lastActiveBookID: activeBook?.id)
    }
    
    /// Writes the book list. Pass `syncing` when a book's synced details
    /// (its name) changed, so iCloud picks it up.
    private func saveBookIndex(syncing bookID: UUID? = nil) {
        let index = bookIndex
        Task {
            do {
                try await BookFiles.saveIndex(index)
                if let bookID { CloudSyncController.shared.localDataChanged(bookID: bookID) }
            } catch {
                SaveFailureReporter.shared.report(error, saving: "list of books")
            }
        }
    }
    
    private func loadBookData(_ book: BookMetadata, transactionStore: TransactionStore) async {
        isLoaded = false
        
        var updatedBook = book
        updatedBook.lastOpened = Date()
        activeBook = updatedBook
        transactionStore.activeBook = updatedBook
        
        if let index = availableBooks.firstIndex(where: { $0.id == book.id }) {
            availableBooks[index] = updatedBook
        }
        
        saveBookIndex()
        
        do {
            try await loadAccounts(for: updatedBook)
            // Transactions load next; recomputeBalances is called at the end of loadTransactions.
            try await transactionStore.loadTransactions(for: updatedBook)
        } catch {
            // Without a book open, nothing (an edit, a sync, a debounced
            // save) can write the half-loaded state over the files.
            activeBook = nil
            transactionStore.activeBook = nil
            loadProblem = Self.unreadableMessage
            return
        }
        
        isLoaded = true
    }
    
    private func loadAccounts(for book: BookMetadata) async throws {
        let fileName = BookFiles.accountsFileName(for: book.id)
        do {
            let data = try await StorageService.shared.load(SavedAccountData.self, from: fileName)
            self.accounts = data.accounts
            self.accountGroups = data.accountGroups
        } catch StorageService.FileError.fileNotFound {
            // A new book.
            self.accounts = []
            self.accountGroups = []
        } catch StorageService.FileError.undecodable {
            try await StorageService.shared.setAside(filename: fileName)
            dataNotice = Self.damagedBookMessage(book.name)
            self.accounts = []
            self.accountGroups = []
        }
        // Balance recompute intentionally deferred: happens after transactions load.
    }
    
    /// Shown when part of a book couldn't be read and was set aside.
    static func damagedBookMessage(_ bookName: String) -> String {
        "Part of “\(bookName)” couldn't be read, so it was set aside and that part of the book starts empty. Restore it from a backup in More › Backups if you have one."
    }
    
    // =========================================================
    // MARK: - Account Persistence (Public)
    // =========================================================
    
    /// Debounced save: coalesces rapid successive calls into a single disk write.
    /// Multiple calls within 500ms will cancel the previous pending write and restart the timer.
    func save() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(nanoseconds: 500_000_000) // 500ms
            guard !Task.isCancelled else { return }
            guard let bookID = activeBook?.id else { return }
            let data = SavedAccountData(accounts: accounts, accountGroups: accountGroups)
            await Self.write(data, bookID: bookID)
        }
    }
    
    /// Bypasses the debounce and writes to disk immediately.
    /// Called when the app is backgrounded to ensure no data is lost.
    func saveImmediately() {
        saveTask?.cancel()
        guard let bookID = activeBook?.id else { return }
        let data = SavedAccountData(accounts: accounts, accountGroups: accountGroups)
        Task {
            await Self.write(data, bookID: bookID)
        }
    }
    
    private static func write(_ data: SavedAccountData, bookID: UUID) async {
        do {
            try await StorageService.shared.save(data, to: BookFiles.accountsFileName(for: bookID))
            CloudSyncController.shared.localDataChanged(bookID: bookID)
        } catch {
            SaveFailureReporter.shared.report(error, saving: "accounts")
        }
    }
    
    // =========================================================
    // MARK: - Account CRUD
    // =========================================================

    func addAccount(name: String,
                    initialAmount: Decimal,
                    isCredit: Bool = false,
                    targetAmount: Decimal? = nil,
                    targetDate: Date? = nil,
                    paymentFrequency: PaymentFrequency? = nil,
                    groupIDs: Set<UUID> = []) {
        let account = Account(
            name: name.trimmedName,
            initialAmount: initialAmount,
            isCredit: isCredit,
            targetAmount: targetAmount,
            targetDate: targetDate,
            paymentFrequency: paymentFrequency
        )
        accounts.append(account)
        for index in accountGroups.indices where groupIDs.contains(accountGroups[index].id) {
            accountGroups[index].memberIDs.append(account.id)
        }
        recomputeBalances(using: transactionStore?.transactions ?? [])
        save()
    }
    
    func addAccountGroup(name: String, memberIDs: [UUID]) {
        let group = AccountGroup(name: name.trimmedName, memberIDs: memberIDs)
        accountGroups.append(group)
        recomputeBalances(using: transactionStore?.transactions ?? [])
        save()
    }

    func updateAccount(id: UUID,
                       name: String,
                       initialAmount: Decimal,
                       targetAmount: Decimal? = nil,
                       targetDate: Date? = nil,
                       paymentFrequency: PaymentFrequency? = nil) {
        if let index = accounts.firstIndex(where: { $0.id == id }) {
            accounts[index].name = name.trimmedName
            accounts[index].initialAmount = initialAmount
            accounts[index].targetAmount = targetAmount
            accounts[index].targetDate = targetDate
            accounts[index].paymentFrequency = paymentFrequency
            recomputeBalances(using: transactionStore?.transactions ?? [])
            save()
        }
    }

    func deleteAccount(_ account: Account) {
        accounts.removeAll { $0.id == account.id }
        
        for i in 0..<accountGroups.count {
            accountGroups[i].memberIDs.removeAll { $0 == account.id }
        }
        
        recomputeBalances(using: transactionStore?.transactions ?? [])
        save()
    }
    
    /// A Goal that has been reached becomes an ordinary Debit account: the
    /// target and its savings plan are removed. The balance doesn't change.
    func convertGoalToDebit(_ accountID: UUID) {
        guard let index = accounts.firstIndex(where: { $0.id == accountID }),
              accounts[index].accountType == .goal else { return }
        accounts[index].targetAmount = nil
        accounts[index].targetDate = nil
        accounts[index].paymentFrequency = nil
        save()
    }

    /// A Limit account that went over its limit becomes a Debt account, which
    /// blocks new spending until it's paid down. Its payment plan is kept.
    func convertLimitToDebt(_ accountID: UUID) {
        guard let index = accounts.firstIndex(where: { $0.id == accountID }),
              accounts[index].accountType == .limit else { return }
        accounts[index].targetAmount = nil
        save()
    }
    
    func updateAccountGroup(_ group: AccountGroup) {
        if let index = accountGroups.firstIndex(where: { $0.id == group.id }) {
            accountGroups[index] = group
            accountGroups[index].name = group.name.trimmedName
            recomputeBalances(using: transactionStore?.transactions ?? [])
            save()
        }
    }
    
    func deleteAccountGroup(_ group: AccountGroup) {
        if let index = accountGroups.firstIndex(where: { $0.id == group.id }) {
            accountGroups.remove(at: index)
            // Drop it from any group it was nested in, as deleteAccount does.
            for i in accountGroups.indices {
                accountGroups[i].memberIDs.removeAll { $0 == group.id }
            }
            recomputeBalances(using: transactionStore?.transactions ?? [])
            save()
        }
    }
    
    
    // =========================================================
    // MARK: - Account Balance
    // =========================================================
    
    /// The account's balance. Uses the cached value when `account` is the
    /// stored account (the cache is refreshed on every change); computes it
    /// for an edited copy, whose figures may differ.
    func balance(for account: Account, transactions: [Transaction]) -> Decimal {
        if let cached = balances[account.id], accounts.contains(account) {
            return cached
        }
        return FinancialCalculator.balance(for: account, in: transactions)
    }

    func groupBalance(_ group: AccountGroup, transactions: [Transaction]) -> Decimal {
        FinancialCalculator.groupBalance(
            group,
            in: accountGroups,
            accounts: accounts,
            transactions: transactions
        )
    }
    
    /// Recomputes balances for all accounts and groups from scratch.
    /// Called whenever accounts change or transactions are loaded/mutated.
    func recomputeBalances(using transactions: [Transaction]) {
        var newBalances: [UUID: Decimal] = [:]
        for account in accounts {
            newBalances[account.id] = FinancialCalculator.balance(for: account, in: transactions)
        }
        balances = newBalances
        
        var newGroupBalances: [UUID: Decimal] = [:]
        for group in accountGroups {
            newGroupBalances[group.id] = FinancialCalculator.groupBalance(
                group, in: accountGroups, accounts: accounts, transactions: transactions
            )
        }
        groupBalances = newGroupBalances
    }
    
    
    // =========================================================
    // MARK: - Archive Operations
    // =========================================================

    func archiveAccount(_ account: Account) {
        if let index = accounts.firstIndex(where: { $0.id == account.id }) {
            accounts[index].archivedDate = Date()
            recomputeBalances(using: transactionStore?.transactions ?? [])
            save()
        }
    }

    func unarchiveAccount(_ account: Account) {
        if let index = accounts.firstIndex(where: { $0.id == account.id }) {
            accounts[index].archivedDate = nil
            recomputeBalances(using: transactionStore?.transactions ?? [])
            save()
        }
    }
    
    
    // =========================================================
    // MARK: - Group Operations
    // =========================================================
    
    func members(for group: AccountGroup) -> [MemberType] {
        var result: [MemberType] = []
        
        for memberID in group.memberIDs {
            if let account = accounts.first(where: { $0.id == memberID }) {
                result.append(.account(account))
            } else if let childGroup = accountGroups.first(where: { $0.id == memberID }) {
                result.append(.group(childGroup))
            }
        }
        
        return result
    }
    
    func depth(of group: AccountGroup) -> Int {
        group.depth(in: accountGroups)
    }
    
    func allAccountIDs(in group: AccountGroup) -> [UUID] {
        Array(group.allAccountIDs(in: accountGroups, accounts: accounts))
    }
    
    
    // =========================================================
    // MARK: - Reconciliation
    // =========================================================
    
    func markAccountAsReconciled(_ accountID: UUID) {
        if let index = accounts.firstIndex(where: { $0.id == accountID }) {
            accounts[index].lastReconciledDate = Date()
            save()
        }
    }
    
    
    // =========================================================
    // MARK: - Default Data
    // =========================================================

    /// Names of the sample accounts a new book starts with.
    nonisolated static let sampleAccountNames: Set<String> = [
        "Main Checking", "Daily Driver Card", "Laptop Fund", "Student Loan"
    ]

    func initializeDefaultsIfNeeded() {
        guard accounts.isEmpty else { return }
        
        addAccount(name: "Main Checking", initialAmount: 2500.00, isCredit: false)
        addAccount(name: "Daily Driver Card", initialAmount: 0.00, isCredit: true, targetAmount: 2000.00)
        addAccount(name: "Laptop Fund", initialAmount: 450.00, isCredit: false, targetAmount: 2000.00)
        addAccount(name: "Student Loan", initialAmount: 15000.00, isCredit: true, targetAmount: 0.00)
    }
}


// =========================================================
// MARK: - Whole-Book Access (iCloud sync, backup, restore)
// =========================================================

extension AccountStore {

    /// The open book as it is in memory, including unsaved edits.
    func snapshotOfActiveBook(transactionStore: TransactionStore) -> BookSnapshot {
        var snapshot = BookSnapshot(book: activeBook ?? BookMetadata(name: ""))
        snapshot.accounts = accounts
        snapshot.accountGroups = accountGroups
        snapshot.transactions = transactionStore.transactions
        snapshot.categories = transactionStore.categories
        snapshot.templates = transactionStore.templates
        snapshot.insightPresets = transactionStore.insightPresets
        snapshot.remarkBuckets = transactionStore.remarkBuckets
        snapshot.orphanDetails = transactionStore.orphanDetails
        return snapshot
    }

    /// Swaps the open book's contents for `snapshot`, without writing to disk.
    func replaceActiveBookContents(with snapshot: BookSnapshot, transactionStore: TransactionStore) {
        if accounts != snapshot.accounts { accounts = snapshot.accounts }
        if accountGroups != snapshot.accountGroups { accountGroups = snapshot.accountGroups }
        if transactionStore.transactions != snapshot.transactions { transactionStore.transactions = snapshot.transactions }
        if transactionStore.categories != snapshot.categories { transactionStore.categories = snapshot.categories }
        if transactionStore.insightPresets != snapshot.insightPresets { transactionStore.insightPresets = snapshot.insightPresets }
        if transactionStore.remarkBuckets != snapshot.remarkBuckets { transactionStore.remarkBuckets = snapshot.remarkBuckets }
        if transactionStore.orphanDetails != snapshot.orphanDetails { transactionStore.orphanDetails = snapshot.orphanDetails }
        if transactionStore.templates != snapshot.templates {
            transactionStore.templates = snapshot.templates
            NotificationManager.shared.updateReminders(for: snapshot.templates, bookID: snapshot.book.id)
        }
        if let active = activeBook, active.name != snapshot.book.name || active.created != snapshot.book.created {
            activeBook?.name = snapshot.book.name
            activeBook?.created = snapshot.book.created
            if let index = availableBooks.firstIndex(where: { $0.id == active.id }) {
                availableBooks[index].name = snapshot.book.name
                availableBooks[index].created = snapshot.book.created
            }
            saveBookIndex()
        }
        recomputeBalances(using: transactionStore.transactions)
    }

    /// Writes the open book's files now and waits for the write. Returns
    /// false if it failed.
    func persistActiveBook(transactionStore: TransactionStore) async -> Bool {
        guard let book = activeBook else { return false }
        // Any debounced save would only write the same data again.
        saveTask?.cancel()
        transactionStore.cancelPendingSave()
        do {
            try await BookFiles.save(snapshotOfActiveBook(transactionStore: transactionStore))
            // Unsaved local edits were written too; sync compares and sends them.
            CloudSyncController.shared.localDataChanged(bookID: book.id)
            return true
        } catch {
            return false
        }
    }

    /// The local book that incoming changes belong to, added to the book
    /// list first if this device hasn't seen it yet.
    func bookForIncomingChanges(bookID: UUID, changes: [RemoteChange]) async throws -> BookMetadata {
        if let existing = availableBooks.first(where: { $0.id == bookID }) {
            return existing
        }
        var book = BookMetadata(id: bookID, name: "Book from iCloud")
        // Name it straight away if its details came in the same batch.
        var named = BookSnapshot(book: book)
        named.apply(changes.filter {
            if case .upsert(.book, _) = $0 { return true }
            return false
        })
        book = named.book
        availableBooks.append(book)
        try await BookFiles.saveIndex(bookIndex)
        return book
    }

    /// Updates a closed book's name and creation date from iCloud.
    func updateBookInfo(_ book: BookMetadata) async throws {
        guard let index = availableBooks.firstIndex(where: { $0.id == book.id }) else { return }
        availableBooks[index].name = book.name
        availableBooks[index].created = book.created
        try await BookFiles.saveIndex(bookIndex)
    }

    /// Removes a book from this device only (it was deleted on another
    /// device, or is an unused starter book). If it's open, another book
    /// opens first.
    func removeBookLocally(_ bookID: UUID, transactionStore: TransactionStore) async {
        guard availableBooks.contains(where: { $0.id == bookID }) else { return }
        if activeBook?.id == bookID {
            if let other = availableBooks.first(where: { $0.id != bookID }) {
                await loadBookData(other, transactionStore: transactionStore)
            } else {
                availableBooks.removeAll { $0.id == bookID }
                await createDefaultBook(transactionStore: transactionStore)
                await BookFiles.delete(bookID: bookID)
                return
            }
        }
        availableBooks.removeAll { $0.id == bookID }
        try? await BookFiles.saveIndex(bookIndex)
        await BookFiles.delete(bookID: bookID)
        NotificationManager.shared.updateReminders(for: [], bookID: bookID)
    }
}


// =========================================================
// MARK: - Backup & Restore
// =========================================================

/// Where a book from a backup file goes.
enum RestoreDestination: Hashable {
    case skip
    case newBook
    /// Overwrites the contents of this local book.
    case replace(UUID)
}

extension AccountStore {

    /// A backup of the open book, or of every book. The open book is taken
    /// from memory so unsaved edits are included.
    func makeBackupArchive(transactionStore: TransactionStore, allBooks: Bool) async throws -> BackupArchive {
        let active = snapshotOfActiveBook(transactionStore: transactionStore)
        var books = [ArchivedBook(book: active.book, data: active.savedData)]
        if allBooks {
            for book in availableBooks where book.id != active.book.id {
                let snapshot = try await BookFiles.load(book)
                books.append(ArchivedBook(book: book, data: snapshot.savedData))
            }
        }
        return BackupArchive(exportedAt: Date(), books: books)
    }

    func restore(_ archived: ArchivedBook, to destination: RestoreDestination,
                 transactionStore: TransactionStore) async throws {
        switch destination {
        case .skip:
            return

        case .replace(let bookID):
            guard let target = availableBooks.first(where: { $0.id == bookID }) else {
                throw RestoreError.bookMissing
            }
            // The local book keeps its identity and name; only its contents change.
            let snapshot = BookSnapshot(book: target, data: archived.data)
            if bookID == activeBook?.id {
                replaceActiveBookContents(with: snapshot, transactionStore: transactionStore)
                transactionStore.assignSystemRoles()
                guard await persistActiveBook(transactionStore: transactionStore) else {
                    throw RestoreError.writeFailed
                }
            } else {
                try await BookFiles.save(snapshot)
                CloudSyncController.shared.localDataChanged(bookID: bookID)
            }

        case .newBook:
            let idInUse = availableBooks.contains { $0.id == archived.book.id }
            let nameInUse = availableBooks.contains { $0.name == archived.book.name }
            let book = BookMetadata(id: idInUse ? UUID() : archived.book.id,
                                    name: nameInUse ? "\(archived.book.name) (Restored)" : archived.book.name,
                                    created: archived.book.created)
            try await BookFiles.save(BookSnapshot(book: book, data: archived.data))
            availableBooks.append(book)
            try await BookFiles.saveIndex(bookIndex)
            CloudSyncController.shared.localDataChanged(bookID: book.id)
        }
    }

    enum RestoreError: LocalizedError {
        case bookMissing, writeFailed

        var errorDescription: String? {
            switch self {
            case .bookMissing: return "The book to replace no longer exists."
            case .writeFailed: return "The restored book couldn't be saved. Check that your device has free space."
            }
        }
    }
}


// =========================================================
// MARK: - Supporting Types
// =========================================================

enum MemberType: Sendable {
    case account(Account)
    case group(AccountGroup)
    
    var id: UUID {
        switch self {
        case .account(let account): return account.id
        case .group(let group):     return group.id
        }
    }
    
    var name: String {
        switch self {
        case .account(let account): return account.name
        case .group(let group):     return group.name
        }
    }
}
