//
//  TransactionStore.swift
//  Pocket Ledger
//
//  Created by Zhi Zheng Yeo on 10/2/26.
//

import Foundation
import SwiftUI
import Combine

@MainActor
class TransactionStore: ObservableObject {
    @Published var transactions: [Transaction] = [] {
        // Any change to history invalidates the remark index used for
        // autocomplete and "Last time"; it's rebuilt lazily on next use.
        didSet { remarkIndexCache = nil; detailIndexCache = nil }
    }
    
    /// Cache for `remarkIndex` (see EntrySuggestions.swift).
    var remarkIndexCache: RemarkIndex?
    /// Cache for `detailIndex` (see DetailSuggestions.swift).
    var detailIndexCache: DetailValueIndex?
    @Published var categories: [Category] = [] {
        // System-category IDs may change.
        didSet { remarkIndexCache = nil; detailIndexCache = nil }
    }
    @Published var templates: [TransactionTemplate] = []
    /// Transactions recorded moments ago, so the list can point them out
    /// once. The list clears this after showing them.
    @Published var justAddedIDs: Set<UUID> = []
    @Published var insightPresets: [InsightPreset] = []
    @Published var remarkBuckets: [RemarkBucket] = []
    /// Who/Place/Tags records whose transaction hasn't arrived (see
    /// BookSnapshot.orphanDetails). Kept and written back untouched.
    var orphanDetails: [TransactionDetails] = []
    
    /// Set by AccountStore during book switches. Used to derive the correct save filename.
    @Published var activeBook: BookMetadata?
    
    // MARK: - Cross-Store Reference
    // Weak to avoid a retain cycle. Set by PocketLedgerApp on startup.
    weak var accountStore: AccountStore?
    
    // MARK: - Debounce
    private var saveTask: Task<Void, Never>?
    
    
    // =========================================================
    // MARK: - Persistence
    // =========================================================
    
    /// Loads the book's transactions file. A missing file means a new book;
    /// a damaged one is set aside and the book starts empty. Throws when the
    /// file can't be read at all, so the caller doesn't save over it.
    func loadTransactions(for book: BookMetadata) async throws {
        let fileName = BookFiles.transactionsFileName(for: book.id)
        do {
            let data = try await StorageService.shared.load(SavedTransactionData.self, from: fileName)
            self.transactions   = data.transactions
            self.categories     = data.categories
            self.templates      = data.templates
            self.insightPresets = data.insightPresets
            self.remarkBuckets  = data.remarkBuckets
            self.orphanDetails  = data.orphanDetails
            
            // One-time migration: fold tag names from pre-remark data
            // into transaction and template remarks.
            migrateLegacyTags(data.legacyTags)
            assignSystemRoles()
        } catch let error as StorageService.FileError {
            switch error {
            case .fileNotFound:
                break // A new book.
            case .undecodable:
                try await StorageService.shared.setAside(filename: fileName)
                accountStore?.dataNotice = AccountStore.damagedBookMessage(book.name)
            case .unreadable:
                throw error
            }
            self.transactions   = []
            self.categories     = []
            self.templates      = []
            self.insightPresets = []
            self.remarkBuckets  = []
            self.orphanDetails  = []
        }
        
        // Recompute balances once after all data is loaded for this book.
        accountStore?.recomputeBalances(using: self.transactions)
        
        if let book = activeBook {
            NotificationManager.shared.updateReminders(for: templates, bookID: book.id)
        }
    }
    
    /// Debounced save: coalesces rapid successive calls into a single disk write.
    /// Multiple calls within 500ms will cancel the previous pending write and restart the timer.
    func save() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(nanoseconds: 500_000_000) // 500ms
            guard !Task.isCancelled else { return }
            guard let bookID = activeBook?.id else { return }
            await Self.write(savedData, bookID: bookID)
        }
    }
    
    /// Bypasses the debounce and writes to disk immediately.
    /// Called when the app is backgrounded to ensure no data is lost.
    func saveImmediately() {
        saveTask?.cancel()
        guard let bookID = activeBook?.id else { return }
        let data = savedData
        Task {
            await Self.write(data, bookID: bookID)
        }
    }
    
    /// Drops a debounced save that hasn't run yet. Used when the caller
    /// writes the book itself.
    func cancelPendingSave() {
        saveTask?.cancel()
    }
    
    private var savedData: SavedTransactionData {
        SavedTransactionData(transactions: transactions,
                             categories: categories,
                             templates: templates,
                             insightPresets: insightPresets,
                             remarkBuckets: remarkBuckets,
                             orphanDetails: orphanDetails)
    }
    
    private static func write(_ data: SavedTransactionData, bookID: UUID) async {
        do {
            try await StorageService.shared.save(data, to: BookFiles.transactionsFileName(for: bookID))
            CloudSyncController.shared.localDataChanged(bookID: bookID)
        } catch {
            SaveFailureReporter.shared.report(error, saving: "transactions")
        }
    }
    
    /// Gives a book with no categories the starter set.
    func initializeDefaultsIfNeeded() {
        guard categories.isEmpty else { return }
        categories = Category.starterSet
        save()
    }

    
    // =========================================================
    // MARK: - Transaction CRUD
    // =========================================================
    
    func addTransaction(id: UUID? = nil,
                        linkedTransactionID: UUID? = nil,
                        type: TransactionType,
                        accountID: UUID,
                        categoryID: UUID,
                        amount: Decimal,
                        date: Date,
                        isOutlier: Bool = false,
                        remark: String = "",
                        who: [String] = [],
                        place: String = "",
                        tags: [String] = []) {
        let transaction = Transaction(id: id,
                                      linkedTransactionID: linkedTransactionID,
                                      type: type,
                                      accountID: accountID,
                                      categoryID: categoryID,
                                      amount: amount,
                                      date: date,
                                      isOutlier: isOutlier,
                                      remark: remark,
                                      who: who,
                                      place: place,
                                      tags: tags)
        transactions.append(transaction)
        justAddedIDs.insert(transaction.id)
        accountStore?.recomputeBalances(using: transactions)
        save()
    }
    
    func updateTransaction(_ transaction: Transaction) {
        if let index = transactions.firstIndex(where: { $0.id == transaction.id }) {
            transactions[index] = transaction
            
            // Sync logic: update partner if linked
            if let linkedID = transaction.linkedTransactionID,
               let linkedIndex = transactions.firstIndex(where: { $0.id == linkedID }) {
                
                var partner = transactions[linkedIndex]
                partner.amount    = transaction.amount
                partner.date      = transaction.date
                partner.isOutlier = transaction.isOutlier
                partner.remark    = transaction.remark
                partner.who       = transaction.who
                partner.place     = transaction.place
                partner.tags      = transaction.tags
                transactions[linkedIndex] = partner
            }
            
            accountStore?.recomputeBalances(using: transactions)
            save()
        }
    }
    
    // MARK: Transfers
    
    /// Records a transfer between two of the user's accounts as two linked
    /// transactions: an outflow from `fromAccountID` and an inflow into
    /// `toAccountID`, both in the Transfer system category.
    func addTransfer(from fromAccountID: UUID, to toAccountID: UUID, amount: Decimal, date: Date,
                     isOutlier: Bool = false, remark: String = "",
                     who: [String] = [], place: String = "", tags: [String] = []) {
        let outID = UUID.v7(), inID = UUID.v7()
        let outCategory = systemCategoryID(for: .transfer, type: .outflow)
        let inCategory = systemCategoryID(for: .transfer, type: .inflow)
        transactions.append(Transaction(id: outID, linkedTransactionID: inID, type: .outflow,
                                        accountID: fromAccountID, categoryID: outCategory, amount: amount,
                                        date: date, isOutlier: isOutlier, remark: remark,
                                        who: who, place: place, tags: tags))
        transactions.append(Transaction(id: inID, linkedTransactionID: outID, type: .inflow,
                                        accountID: toAccountID, categoryID: inCategory, amount: amount,
                                        date: date, isOutlier: isOutlier, remark: remark,
                                        who: who, place: place, tags: tags))
        justAddedIDs.formUnion([outID, inID])
        accountStore?.recomputeBalances(using: transactions)
        save()
    }
    
    /// Updates both legs of a transfer. `leg` may be either one; the
    /// outflow leg is always the From side.
    func updateTransfer(_ leg: Transaction, from fromAccountID: UUID, to toAccountID: UUID,
                        amount: Decimal, date: Date, isOutlier: Bool, remark: String,
                        who: [String] = [], place: String = "", tags: [String] = []) {
        let ids = [leg.id, leg.linkedTransactionID].compactMap { $0 }
        for index in transactions.indices where ids.contains(transactions[index].id) {
            transactions[index].accountID = transactions[index].type == .outflow ? fromAccountID : toAccountID
            transactions[index].amount = amount
            transactions[index].date = date
            transactions[index].isOutlier = isOutlier
            transactions[index].remark = remark
            transactions[index].who = who
            transactions[index].place = place
            transactions[index].tags = tags
        }
        accountStore?.recomputeBalances(using: transactions)
        save()
    }
    
    func deleteTransaction(_ transaction: Transaction) {
        if let index = transactions.firstIndex(where: { $0.id == transaction.id }) {
            transactions.remove(at: index)
        }
        
        if let linkedID = transaction.linkedTransactionID,
           let linkedIndex = transactions.firstIndex(where: { $0.id == linkedID }) {
            transactions.remove(at: linkedIndex)
        }
        
        accountStore?.recomputeBalances(using: transactions)
        save()
    }

    
    // =========================================================
    // MARK: - Legacy Tag Migration
    // =========================================================
    
    /// Folds tag names from pre-remark data into remarks (see LegacyTagMigration).
    func migrateLegacyTags(_ legacyTags: [LegacyTag]) {
        if LegacyTagMigration.fold(legacyTags, transactions: &transactions, templates: &templates) {
            save()
        }
    }
    
    
    // =========================================================
    // MARK: - System Categories
    // =========================================================
    
    /// One-time migration: tags the app's own categories with a role, so
    /// they're recognised by role rather than by name from now on.
    /// - A category used by any transfer leg is the transfer category.
    /// - An unused "Transfer" with the app's ⇆ emoji is too.
    /// - "Reconciliation Adjustment" is the plug category.
    /// Safe to call repeatedly; it only touches categories without a role.
    func assignSystemRoles() {
        let usedByTransfers = Set(transactions.filter { $0.linkedTransactionID != nil }.map { $0.categoryID })
        var changed = false
        for i in categories.indices where categories[i].systemRole == nil {
            let category = categories[i]
            if usedByTransfers.contains(category.id) ||
                (category.name == Category.transferName && category.emoji == "⇆") {
                categories[i].systemRole = .transfer
                changed = true
            } else if category.name == Category.reconciliationAdjustmentName {
                categories[i].systemRole = .reconciliationAdjustment
                changed = true
            }
        }
        if changed { save() }
    }
    
    /// The system category for `role` and `type`, created if missing.
    func systemCategoryID(for role: CategorySystemRole, type: CategoryType) -> UUID {
        if let existing = categories.first(where: { $0.systemRole == role && $0.type == type }) {
            return existing.id
        }
        let category: Category
        switch role {
        case .transfer:
            category = Category(name: Category.transferName, type: type, emoji: "⇆", systemRole: role)
        case .reconciliationAdjustment:
            category = Category(name: Category.reconciliationAdjustmentName, type: type, emoji: "⚖️", systemRole: role)
        }
        categories.append(category)
        save()
        return category.id
    }
    
    /// IDs of every category with this role (both inflow and outflow).
    func systemCategoryIDs(for role: CategorySystemRole) -> Set<UUID> {
        Set(categories.filter { $0.systemRole == role }.map { $0.id })
    }
    
    
    // =========================================================
    // MARK: - Remark Autocomplete
    // =========================================================
    
    // Suggestions, "Last time" recall, suggested categories and the
    // last-used account live in EntrySuggestions.swift.
    
    
    // =========================================================
    // MARK: - Remark Buckets
    // =========================================================
    
    /// Adds a new bucket or updates an existing one (matched by id).
    func saveBucket(_ bucket: RemarkBucket) {
        var bucket = bucket
        bucket.name = bucket.name.trimmedName
        if let index = remarkBuckets.firstIndex(where: { $0.id == bucket.id }) {
            remarkBuckets[index] = bucket
        } else {
            remarkBuckets.append(bucket)
        }
        save()
    }
    
    func deleteBucket(_ bucket: RemarkBucket) {
        remarkBuckets.removeAll { $0.id == bucket.id }
        save()
    }
    
    
    // =========================================================
    // MARK: - Insight Presets
    // =========================================================
    
    func savePreset(_ preset: InsightPreset) {
        var preset = preset
        preset.name = preset.name.trimmedName
        if let index = insightPresets.firstIndex(where: { $0.id == preset.id }) {
            insightPresets[index] = preset
        } else {
            insightPresets.append(preset)
        }
        save()
    }
    
    func deletePreset(_ preset: InsightPreset) {
        insightPresets.removeAll { $0.id == preset.id }
        save()
    }
    
    
    // =========================================================
    // MARK: - Templates
    // =========================================================

        func addTemplate(name: String,
                         type: TransactionType,
                         accountID: UUID? = nil,
                         categoryID: UUID? = nil,
                         isOutlier: Bool = false,
                         transferTargetAccountID: UUID? = nil,
                         remark: String = "",
                         who: [String] = [],
                         place: String = "",
                         tags: [String] = []) {
            let template = TransactionTemplate(name: name.trimmedName,
                                               type: type,
                                               accountID: accountID,
                                               categoryID: categoryID,
                                               isOutlier: isOutlier,
                                               transferTargetAccountID: transferTargetAccountID,
                                               remark: remark,
                                               who: who,
                                               place: place,
                                               tags: tags)
            templates.append(template)
            save()
            updateReminders()
        }
        
        func updateTemplate(_ template: TransactionTemplate) {
            if let index = templates.firstIndex(where: { $0.id == template.id }) {
                let oldTemplate = templates[index]
                templates[index] = template
                templates[index].name = template.name.trimmedName
                
                // If a reminder was removed, immediately cancel that specific notification
                // as a direct safety net (don't rely solely on the batch update).
                if oldTemplate.reminderSchedule != nil && template.reminderSchedule == nil {
                    if let book = activeBook {
                        NotificationManager.shared.removeReminder(for: template.id, bookID: book.id)
                    }
                }
                
                save()
                updateReminders()
            }
        }

        func removeTemplate(_ template: TransactionTemplate) {
            // Immediately cancel the notification for this specific template first
            if template.reminderSchedule != nil, let book = activeBook {
                NotificationManager.shared.removeReminder(for: template.id, bookID: book.id)
            }
            templates.removeAll { $0.id == template.id }
            save()
            updateReminders()
        }
        
        private func updateReminders() {
            if let book = activeBook {
                NotificationManager.shared.updateReminders(for: templates, bookID: book.id)
            }
        }
    
    
    // =========================================================
    // MARK: - Categories
    // =========================================================
    
    func addCategory(name: String, type: CategoryType, emoji: String) {
        let category = Category(name: name.trimmedName, type: type, emoji: emoji.trimmedName)
        categories.append(category)
        save()
    }

    func updateCategory(id: UUID, name: String, type: CategoryType, emoji: String) {
        if let index = categories.firstIndex(where: { $0.id == id }), !categories[index].isSystemCategory {
            categories[index].name  = name.trimmedName
            categories[index].type  = type
            categories[index].emoji = emoji.trimmedName
            save()
        }
    }
    
    /// Deletes a user category. Transactions that used it keep its ID and
    /// show as Unknown. The app's system categories can't be deleted.
    func deleteCategory(_ category: Category) {
        guard !category.isSystemCategory else { return }
        categories.removeAll { $0.id == category.id }
        save()
    }

    func setCategory(_ category: Category, archived: Bool) {
        guard let index = categories.firstIndex(where: { $0.id == category.id }),
              !categories[index].isSystemCategory else { return }
        categories[index].isArchived = archived
        save()
    }

    /// How many transactions are filed under the category.
    func transactionCount(inCategory id: UUID) -> Int {
        transactions.reduce(0) { $1.categoryID == id ? $0 + 1 : $0 }
    }

    func deleteTransactions(withIDs ids: Set<UUID>) {
        var allIDs = ids
        for id in ids {
            if let linked = transactions.first(where: { $0.id == id })?.linkedTransactionID {
                allIDs.insert(linked)
            }
        }
        transactions.removeAll { allIDs.contains($0.id) }
        accountStore?.recomputeBalances(using: transactions)
        save()
    }

}
