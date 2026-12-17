//
//  BookFiles.swift
//  Pocket Ledger
//
//  One place for the on-disk layout of a book, and a value type holding a
//  whole book so sync, backup and restore can work with it as one unit.
//

import Foundation

/// Every piece of data that belongs to one book.
nonisolated struct BookSnapshot: Sendable, Equatable {
    var book: BookMetadata
    var accounts: [Account] = []
    var accountGroups: [AccountGroup] = []
    var transactions: [Transaction] = []
    var categories: [Category] = []
    var templates: [TransactionTemplate] = []
    var insightPresets: [InsightPreset] = []
    var remarkBuckets: [RemarkBucket] = []
    /// Details records whose transaction isn't here (yet): a sync can deliver
    /// a details record a page ahead of its transaction.
    var orphanDetails: [TransactionDetails] = []

    var accountData: SavedAccountData {
        SavedAccountData(accounts: accounts, accountGroups: accountGroups)
    }

    var transactionData: SavedTransactionData {
        SavedTransactionData(transactions: transactions,
                             categories: categories,
                             templates: templates,
                             insightPresets: insightPresets,
                             remarkBuckets: remarkBuckets,
                             orphanDetails: orphanDetails)
    }

    /// The book in the format used by JSON backups.
    var savedData: SavedData {
        SavedData(accounts: accounts,
                  accountGroups: accountGroups,
                  categories: categories,
                  transactions: transactions,
                  templates: templates,
                  insightPresets: insightPresets,
                  remarkBuckets: remarkBuckets,
                  orphanDetails: orphanDetails)
    }

    init(book: BookMetadata) {
        self.book = book
    }

    /// A book from a backup file, with tags from pre-remark backups folded
    /// into remarks.
    init(book: BookMetadata, data: SavedData) {
        self.book = book
        accounts = data.accounts
        accountGroups = data.accountGroups
        transactions = data.transactions
        categories = data.categories
        templates = data.templates
        insightPresets = data.insightPresets
        remarkBuckets = data.remarkBuckets
        orphanDetails = data.orphanDetails
        _ = LegacyTagMigration.fold(data.legacyTags, transactions: &transactions, templates: &templates)
    }

    /// True for a book that still holds only the sample data a fresh install
    /// creates. Used when turning on iCloud on a second device, so its
    /// untouched starter book doesn't get uploaded next to the real one.
    var isUntouchedStarterBook: Bool {
        transactions.isEmpty && templates.isEmpty && accountGroups.isEmpty &&
        remarkBuckets.isEmpty && insightPresets.isEmpty &&
        Set(accounts.map(\.name)).isSubset(of: AccountStore.sampleAccountNames) &&
        Set(categories.filter { !$0.isSystemCategory }.map(\.name))
            .isSubset(of: Set(Category.starterSet.map(\.name)))
    }
}

/// File names and whole-book load/save.
nonisolated enum BookFiles {
    static let indexFileName = "book_index.json"

    static func accountsFileName(for bookID: UUID) -> String {
        "accounts_\(bookID.uuidString).json"
    }

    static func transactionsFileName(for bookID: UUID) -> String {
        "transactions_\(bookID.uuidString).json"
    }

    static func loadIndex() async -> BookIndex? {
        try? await StorageService.shared.load(BookIndex.self, from: indexFileName)
    }

    static func saveIndex(_ index: BookIndex) async throws {
        try await StorageService.shared.save(index, to: indexFileName)
    }

    /// Loads a book from disk. Missing files load as empty, as a brand-new
    /// book has none yet.
    static func load(_ book: BookMetadata) async throws -> BookSnapshot {
        var snapshot = BookSnapshot(book: book)
        let storage = StorageService.shared

        if await storage.fileExists(filename: accountsFileName(for: book.id)) {
            let data = try await storage.load(SavedAccountData.self, from: accountsFileName(for: book.id))
            snapshot.accounts = data.accounts
            snapshot.accountGroups = data.accountGroups
        }
        if await storage.fileExists(filename: transactionsFileName(for: book.id)) {
            let data = try await storage.load(SavedTransactionData.self, from: transactionsFileName(for: book.id))
            snapshot.transactions = data.transactions
            snapshot.categories = data.categories
            snapshot.templates = data.templates
            snapshot.insightPresets = data.insightPresets
            snapshot.remarkBuckets = data.remarkBuckets
            snapshot.orphanDetails = data.orphanDetails
        }
        return snapshot
    }

    static func save(_ snapshot: BookSnapshot) async throws {
        try await StorageService.shared.save(snapshot.accountData, to: accountsFileName(for: snapshot.book.id))
        try await StorageService.shared.save(snapshot.transactionData, to: transactionsFileName(for: snapshot.book.id))
    }

    static func delete(bookID: UUID) async {
        try? await StorageService.shared.delete(filename: accountsFileName(for: bookID))
        try? await StorageService.shared.delete(filename: transactionsFileName(for: bookID))
    }

    /// A book list rebuilt from the book files present in Documents, for
    /// when the index itself is damaged. Books get placeholder names.
    static func recoveredIndex(fromFileNames names: [String]) -> BookIndex {
        var ids: [UUID] = []
        for name in names.sorted() where name.hasSuffix(".json") {
            let stem = name.dropLast(".json".count)
            for prefix in ["accounts_", "transactions_"] where stem.hasPrefix(prefix) {
                if let id = UUID(uuidString: String(stem.dropFirst(prefix.count))), !ids.contains(id) {
                    ids.append(id)
                }
            }
        }
        let books = ids.enumerated().map { offset, id in
            BookMetadata(id: id, name: ids.count == 1 ? "Recovered Book" : "Recovered Book \(offset + 1)")
        }
        return BookIndex(books: books, lastActiveBookID: books.first?.id)
    }

    /// Every book listed in the index, loaded from disk.
    static func loadAll() async throws -> [BookSnapshot] {
        guard let index = await loadIndex() else { return [] }
        var books: [BookSnapshot] = []
        for book in index.books {
            books.append(try await load(book))
        }
        return books
    }
}
