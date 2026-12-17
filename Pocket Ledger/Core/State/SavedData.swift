//
//  SavedData.swift
//  Pocket Ledger
//
//  Created by Zhi Zheng Yeo on 17/1/26.
//

import Foundation

nonisolated struct InsightPreset: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var name: String
    var excludedAccountIDs: Set<UUID> = []
    var excludedCategoryIDs: Set<UUID> = []
    var excludeOutliers: Bool = false
    /// Amount range. Optional, so presets saved before these existed
    /// decode as "no limit" (synthesized Codable uses decodeIfPresent).
    var minimumAmount: Decimal? = nil
    var maximumAmount: Decimal? = nil
    /// Breakdown mode and Spending/Income view at save time. Optional, so
    /// older presets keep whatever the page shows. The mode is stored as its
    /// raw string: an unknown value then decodes as nil instead of failing
    /// the whole file.
    var breakdownModeRaw: String? = nil
    var showsIncome: Bool? = nil

    var breakdownMode: BreakdownMode? {
        get { breakdownModeRaw.flatMap(BreakdownMode.init(rawValue:)) }
        set { breakdownModeRaw = newValue?.rawValue }
    }

    /// The preset's filters, in the form Insights uses.
    var filters: InsightFilters {
        get {
            InsightFilters(excludedAccountIDs: excludedAccountIDs,
                           excludedCategoryIDs: excludedCategoryIDs,
                           excludeOutliers: excludeOutliers,
                           minimumAmount: minimumAmount,
                           maximumAmount: maximumAmount)
        }
        set {
            excludedAccountIDs = newValue.excludedAccountIDs
            excludedCategoryIDs = newValue.excludedCategoryIDs
            excludeOutliers = newValue.excludeOutliers
            minimumAmount = newValue.minimumAmount
            maximumAmount = newValue.maximumAmount
        }
    }

    /// True when the preset applies no filters at all.
    var isEmpty: Bool {
        excludedAccountIDs.isEmpty && excludedCategoryIDs.isEmpty &&
        !excludeOutliers && minimumAmount == nil && maximumAmount == nil
    }

    // MARK: - Codable Compatibility
    // Presets saved before the tag system was removed contain an
    // "excludedTagIDs" key; it is ignored on decode and never re-encoded.
    enum CodingKeys: String, CodingKey {
        case id, name, excludedAccountIDs, excludedCategoryIDs, excludeOutliers
        case minimumAmount, maximumAmount
        case breakdownModeRaw = "breakdownMode", showsIncome
    }

    /// Sets are written sorted, so the same preset always encodes to the same
    /// bytes. iCloud sync compares encoded bytes to spot changes.
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(excludedAccountIDs.sorted { $0.uuidString < $1.uuidString }, forKey: .excludedAccountIDs)
        try container.encode(excludedCategoryIDs.sorted { $0.uuidString < $1.uuidString }, forKey: .excludedCategoryIDs)
        try container.encode(excludeOutliers, forKey: .excludeOutliers)
        try container.encodeIfPresent(minimumAmount, forKey: .minimumAmount)
        try container.encodeIfPresent(maximumAmount, forKey: .maximumAmount)
        try container.encodeIfPresent(breakdownModeRaw, forKey: .breakdownModeRaw)
        try container.encodeIfPresent(showsIncome, forKey: .showsIncome)
    }
}

// MARK: - Remark Bucket

/// A named umbrella over free-text remarks: "Coffee" = ["starbucks",
/// "*bean", "joe's", "#coffee"]. A transaction belongs to the bucket if its
/// remark matches ANY term (see RemarkMatcher for the term syntax). Buckets
/// are queries, not stamps — editing one retroactively re-groups all history.
nonisolated struct RemarkBucket: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var name: String
    var terms: [String] = []
    
}

// MARK: - Legacy Tag (migration only)

/// Minimal shape of the retired Tag model. Used solely to read old data
/// files so tag names can be folded into transaction remarks on first load.
nonisolated struct LegacyTag: Codable, Sendable {
    let id: UUID
    let name: String
    
    enum CodingKeys: String, CodingKey {
        case id, name
    }
}

nonisolated enum LegacyTagMigration {
    /// Folds tag names from pre-remark data into remarks, then clears the
    /// legacy IDs. Runs once per book: after migration nothing re-encodes
    /// tags or tag IDs, so later loads find nothing to migrate.
    /// Returns true if anything changed.
    static func fold(_ legacyTags: [LegacyTag],
                     transactions: inout [Transaction],
                     templates: inout [TransactionTemplate]) -> Bool {
        let hasWork = transactions.contains { !$0.legacyTagIDs.isEmpty }
                   || templates.contains { !$0.legacyTagIDs.isEmpty }
        guard hasWork else { return false }

        let names = Dictionary(legacyTags.map { ($0.id, $0.name) },
                               uniquingKeysWith: { first, _ in first })

        func merged(_ remark: String, ids: [UUID]) -> String {
            let tagNames = ids.compactMap { names[$0] }
            guard !tagNames.isEmpty else { return remark }
            let joined = tagNames.joined(separator: ", ")
            return remark.isEmpty ? joined : "\(remark) (\(joined))"
        }

        for i in transactions.indices where !transactions[i].legacyTagIDs.isEmpty {
            transactions[i].remark = merged(transactions[i].remark, ids: transactions[i].legacyTagIDs)
            transactions[i].legacyTagIDs = []
        }
        for i in templates.indices where !templates[i].legacyTagIDs.isEmpty {
            templates[i].remark = merged(templates[i].remark, ids: templates[i].legacyTagIDs)
            templates[i].legacyTagIDs = []
        }
        return true
    }
}

/// What an accounts_<book>.json file holds.
nonisolated struct SavedAccountData: Codable, Sendable {
    let accounts: [Account]
    let accountGroups: [AccountGroup]
}

/// What a transactions_<book>.json file holds. Who, Place and Tags are
/// written as a `transactionDetails` array beside `transactions` and
/// joined back on read (see TransactionDetails.swift).
nonisolated struct SavedTransactionData: Codable, Sendable {
    /// With details joined.
    let transactions: [Transaction]
    /// Details records whose transaction isn't in this file.
    let orphanDetails: [TransactionDetails]
    let categories: [Category]
    let templates: [TransactionTemplate]
    let insightPresets: [InsightPreset]
    let remarkBuckets: [RemarkBucket]
    
    /// Tags read from files written before the tag system was removed.
    /// Decoded for migration, never written back.
    let legacyTags: [LegacyTag]
    
    init(transactions: [Transaction],
         categories: [Category],
         templates: [TransactionTemplate],
         insightPresets: [InsightPreset],
         remarkBuckets: [RemarkBucket] = [],
         orphanDetails: [TransactionDetails] = [],
         legacyTags: [LegacyTag] = []) {
        self.transactions = transactions
        self.orphanDetails = orphanDetails
        self.categories = categories
        self.templates = templates
        self.insightPresets = insightPresets
        self.remarkBuckets = remarkBuckets
        self.legacyTags = legacyTags
    }
    
    enum CodingKeys: String, CodingKey {
        case transactions, transactionDetails, categories, templates, insightPresets, remarkBuckets
        case legacyTags = "tags"
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        var transactions = try container.decode([Transaction].self, forKey: .transactions)
        let details = try container.decodeIfPresent([TransactionDetails].self, forKey: .transactionDetails) ?? []
        orphanDetails  = TransactionDetailsJoin.join(details, into: &transactions)
        self.transactions = transactions
        categories     = try container.decodeIfPresent([Category].self, forKey: .categories) ?? []
        templates      = try container.decodeIfPresent([TransactionTemplate].self, forKey: .templates) ?? []
        insightPresets = try container.decodeIfPresent([InsightPreset].self, forKey: .insightPresets) ?? []
        remarkBuckets  = try container.decodeIfPresent([RemarkBucket].self, forKey: .remarkBuckets) ?? []
        legacyTags     = try container.decodeIfPresent([LegacyTag].self, forKey: .legacyTags) ?? []
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(transactions, forKey: .transactions)
        try container.encode(TransactionDetailsJoin.split(transactions, orphans: orphanDetails),
                             forKey: .transactionDetails)
        try container.encode(categories, forKey: .categories)
        try container.encode(templates, forKey: .templates)
        try container.encode(insightPresets, forKey: .insightPresets)
        try container.encode(remarkBuckets, forKey: .remarkBuckets)
        // legacyTags intentionally not encoded
    }
}


nonisolated struct SavedData: Codable, Sendable {
    var accounts: [Account]
    var accountGroups: [AccountGroup]
    var categories: [Category]
    /// With details joined.
    var transactions: [Transaction]
    var templates: [TransactionTemplate]
    var insightPresets: [InsightPreset]
    var remarkBuckets: [RemarkBucket] = []
    /// Details records whose transaction isn't in this backup.
    var orphanDetails: [TransactionDetails] = []
    
    /// Tags read from backups made before the tag system was removed.
    /// Decoded for migration on import, never written back.
    var legacyTags: [LegacyTag] = []
    
    init(accounts: [Account],
         accountGroups: [AccountGroup],
         categories: [Category],
         transactions: [Transaction],
         templates: [TransactionTemplate],
         insightPresets: [InsightPreset],
         remarkBuckets: [RemarkBucket] = [],
         orphanDetails: [TransactionDetails] = [],
         legacyTags: [LegacyTag] = []) {
        self.accounts = accounts
        self.orphanDetails = orphanDetails
        self.accountGroups = accountGroups
        self.categories = categories
        self.transactions = transactions
        self.templates = templates
        self.insightPresets = insightPresets
        self.remarkBuckets = remarkBuckets
        self.legacyTags = legacyTags
    }
    
    enum CodingKeys: String, CodingKey {
        case accounts, accountGroups, categories, transactions, transactionDetails
        case templates, insightPresets, remarkBuckets
        case legacyTags = "tags"
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        accounts       = try container.decode([Account].self, forKey: .accounts)
        accountGroups  = try container.decodeIfPresent([AccountGroup].self, forKey: .accountGroups) ?? []
        categories     = try container.decodeIfPresent([Category].self, forKey: .categories) ?? []
        var transactions = try container.decodeIfPresent([Transaction].self, forKey: .transactions) ?? []
        let details = try container.decodeIfPresent([TransactionDetails].self, forKey: .transactionDetails) ?? []
        orphanDetails  = TransactionDetailsJoin.join(details, into: &transactions)
        self.transactions = transactions
        templates      = try container.decodeIfPresent([TransactionTemplate].self, forKey: .templates) ?? []
        insightPresets = try container.decodeIfPresent([InsightPreset].self, forKey: .insightPresets) ?? []
        remarkBuckets  = try container.decodeIfPresent([RemarkBucket].self, forKey: .remarkBuckets) ?? []
        legacyTags     = try container.decodeIfPresent([LegacyTag].self, forKey: .legacyTags) ?? []
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(accounts, forKey: .accounts)
        try container.encode(accountGroups, forKey: .accountGroups)
        try container.encode(categories, forKey: .categories)
        try container.encode(transactions, forKey: .transactions)
        try container.encode(TransactionDetailsJoin.split(transactions, orphans: orphanDetails),
                             forKey: .transactionDetails)
        try container.encode(templates, forKey: .templates)
        try container.encode(insightPresets, forKey: .insightPresets)
        try container.encode(remarkBuckets, forKey: .remarkBuckets)
        // legacyTags intentionally not encoded
    }
}
