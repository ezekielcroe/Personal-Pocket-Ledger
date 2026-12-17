//
//  DetailSuggestions.swift
//  Pocket Ledger
//
//  Suggestions for the Who, Place and Tags fields, and "Last time" by
//  payee. Built in one pass over history and cached by TransactionStore
//  until transactions change. The Note keeps the phrase and word index in
//  EntrySuggestions.swift.
//
//  Values read from older remarks (see DetailFields) are offered only once
//  they have been used twice, so one-off descriptions ("Dinner with Sam at
//  Lau Pa Sat") don't crowd the list.
//

import Foundation

/// A detail field the form can suggest values for.
enum DetailEntryField: Hashable, Sendable {
    case who, place, tags
}

struct DetailValueIndex: Sendable {

    struct Value: Sendable {
        var text: String
        var count = 0
        var lastUsed: Date
        /// True once any use came from the field itself, not an older remark.
        var isEntered = false
        var categoryCounts: [UUID: Int] = [:]

        var isOffered: Bool { isEntered || count >= 2 }
    }

    private(set) var who: [String: Value] = [:]
    private(set) var place: [String: Value] = [:]
    private(set) var tags: [String: Value] = [:]
    /// Latest inflow/outflow per "type|payee key", for "Last time".
    private(set) var latestByPayee: [String: Transaction] = [:]

    init(transactions: [Transaction], systemCategoryIDs: Set<UUID>) {
        for tx in transactions {
            let isTransferLeg = tx.linkedTransactionID != nil
            if isTransferLeg && tx.type != .outflow { continue }
            if !isTransferLeg && systemCategoryIDs.contains(tx.categoryID) { continue }

            let hasFields = DetailFields.hasFields(who: tx.who, place: tx.place, tags: tx.tags)
            let category = isTransferLeg ? nil : tx.categoryID

            for value in tx.who { Self.add(value, entered: true, tx: tx, category: category, to: &who) }
            if !tx.place.isEmpty { Self.add(tx.place, entered: true, tx: tx, category: category, to: &place) }
            for value in DetailFields.effectiveTags(of: tx) {
                Self.add(value, entered: hasFields, tx: tx, category: category, to: &tags)
            }
            // An older remark's payee is offered for Who once used twice.
            if !hasFields, let payee = DetailFields.payee(of: tx) {
                Self.add(payee, entered: false, tx: tx, category: category, to: &who)
            }

            if !isTransferLeg, let payee = DetailFields.payee(of: tx) {
                let key = Self.latestKey(payee: payee, type: tx.type)
                if let existing = latestByPayee[key], existing.date > tx.date { continue }
                latestByPayee[key] = tx
            }
        }
    }

    private static func add(_ text: String, entered: Bool, tx: Transaction, category: UUID?,
                            to values: inout [String: Value]) {
        let key = DetailFields.key(text)
        guard !key.isEmpty else { return }
        var value = values[key] ?? Value(text: text, lastUsed: tx.date)
        value.count += 1
        value.isEntered = value.isEntered || entered
        if tx.date >= value.lastUsed {
            value.lastUsed = tx.date
            value.text = text
        }
        if let category { value.categoryCounts[category, default: 0] += 1 }
        values[key] = value
    }

    private static func latestKey(payee: String, type: TransactionType) -> String {
        "\(type.rawValue)|\(DetailFields.key(payee))"
    }

    // MARK: Queries

    /// Up to `limit` values completing `fragment` (the text after the last
    /// comma for Who and Tags). Prefix matches first, then values used with
    /// the chosen category, then by use and recency. Values already in the
    /// field (`excluding`, as keys) are left out.
    func suggestions(for field: DetailEntryField, fragment: String, categoryID: UUID?,
                     excluding: Set<String> = [], limit: Int = 3) -> [String] {
        let q = DetailFields.key(fragment)
        let pool: [String: Value]
        switch field {
        case .who:   pool = who
        case .place: pool = place
        case .tags:  pool = tags
        }
        return pool
            .filter { $0.value.isOffered && !excluding.contains($0.key) && $0.key != q }
            .filter { q.isEmpty || $0.key.contains(q) }
            .sorted { a, b in
                let ap = a.key.hasPrefix(q), bp = b.key.hasPrefix(q)
                if ap != bp { return ap }
                if let categoryID {
                    let ac = a.value.categoryCounts[categoryID] ?? 0, bc = b.value.categoryCounts[categoryID] ?? 0
                    if (ac > 0) != (bc > 0) { return ac > 0 }
                }
                if a.value.count != b.value.count { return a.value.count > b.value.count }
                if a.value.lastUsed != b.value.lastUsed { return a.value.lastUsed > b.value.lastUsed }
                return a.key < b.key
            }
            .prefix(limit)
            .map(\.value.text)
    }

    /// True when `fragment` is exactly a value already used in the field.
    func isKnown(_ fragment: String, in field: DetailEntryField) -> Bool {
        let key = DetailFields.key(fragment)
        switch field {
        case .who:   return who[key] != nil
        case .place: return place[key] != nil
        case .tags:  return tags[key] != nil
        }
    }

    /// The most recent inflow/outflow with this payee.
    func lastTransaction(payee: String, type: TransactionType) -> Transaction? {
        guard !DetailFields.key(payee).isEmpty else { return nil }
        return latestByPayee[Self.latestKey(payee: payee, type: type)]
    }

    /// The usual category for a payee, for "Last time".
    func usualCategory(forWho value: String) -> UUID? {
        who[DetailFields.key(value)]?.categoryCounts.max { $0.value < $1.value }?.key
    }
}

// MARK: - TransactionStore API

extension TransactionStore {

    var detailIndex: DetailValueIndex {
        if let cached = detailIndexCache { return cached }
        let systemIDs = Set(categories.filter { $0.isSystemCategory }.map { $0.id })
        let built = DetailValueIndex(transactions: transactions, systemCategoryIDs: systemIDs)
        detailIndexCache = built
        return built
    }
}
