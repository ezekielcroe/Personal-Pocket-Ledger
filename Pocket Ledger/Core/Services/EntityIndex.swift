//
//  EntityIndex.swift
//  Pocket Ledger
//
//  Who, Place and Tag values across history: how often each is used, and
//  the breakdown rows for a period.
//
//  A value gets its own row when it was typed into its field, or when an
//  older remark (read as tags) used it at least twice. That keeps one-off
//  descriptions like "Dinner with Sam at Lau Pa Sat" out of the lists.
//  One transaction can name several people or tags, so rows overlap and
//  show amounts without percentages.
//

import Foundation
import CryptoKit

nonisolated enum EntityField: String, CaseIterable, Hashable, Sendable {
    case who, place, tag
}

nonisolated struct EntityValue: Hashable, Sendable {
    let key: String
    let text: String
    /// Typed into the field, rather than read from an older remark.
    let entered: Bool
}

nonisolated struct EntityIndex: Sendable {

    struct Usage: Sendable {
        var text: String
        var count = 0
        var entered = false
        var lastUsed: Date
    }

    private(set) var usage: [EntityField: [String: Usage]] = [:]

    /// The values a transaction holds in `field`.
    static func values(of tx: Transaction, _ field: EntityField) -> [EntityValue] {
        switch field {
        case .who:
            return tx.who.map { EntityValue(key: DetailFields.key($0), text: $0, entered: true) }
        case .place:
            guard !tx.place.isEmpty else { return [] }
            return [EntityValue(key: DetailFields.key(tx.place), text: tx.place, entered: true)]
        case .tag:
            let entered = DetailFields.hasFields(who: tx.who, place: tx.place, tags: tx.tags)
            return DetailFields.effectiveTags(of: tx).map {
                EntityValue(key: DetailFields.key($0), text: $0, entered: entered)
            }
        }
    }

    /// Usage across all of history. A transfer counts once (its outflow leg).
    init(transactions: [Transaction]) {
        for tx in transactions where tx.linkedTransactionID == nil || tx.type == .outflow {
            for field in EntityField.allCases {
                for value in Self.values(of: tx, field) where !value.key.isEmpty {
                    var entry = usage[field]?[value.key] ?? Usage(text: value.text, lastUsed: tx.date)
                    entry.count += 1
                    entry.entered = entry.entered || value.entered
                    if tx.date >= entry.lastUsed {
                        entry.lastUsed = tx.date
                        entry.text = value.text
                    }
                    usage[field, default: [:]][value.key] = entry
                }
            }
        }
    }

    func qualifies(_ key: String, in field: EntityField) -> Bool {
        guard let entry = usage[field]?[key] else { return false }
        return entry.entered || entry.count >= 2
    }

    /// True when any transaction has a value in `field`.
    func hasData(for field: EntityField) -> Bool {
        !(usage[field]?.isEmpty ?? true)
    }

    /// The display text most recently used for a key.
    func text(for key: String, in field: EntityField) -> String {
        usage[field]?[key]?.text ?? key
    }

    // MARK: Breakdown

    /// Rows for `transactions` (one period's eligible ones), largest first,
    /// plus a catch-all row for those with no qualifying value.
    func breakdown(_ transactions: [Transaction], field: EntityField) -> (items: [AnalyticsItem], rest: AnalyticsItem?) {
        var groups: [String: [Transaction]] = [:]
        var rest: [Transaction] = []
        for tx in transactions {
            let keys = Set(Self.values(of: tx, field).map(\.key).filter { qualifies($0, in: field) })
            if keys.isEmpty { rest.append(tx) }
            for key in keys { groups[key, default: []].append(tx) }
        }
        let kind: AnalyticsItemKind = field == .who ? .who : field == .place ? .place : .tag
        let items = groups.map { key, list in
            AnalyticsItem(id: UUID.stable(field.rawValue + "|" + key), kind: kind, name: text(for: key, in: field),
                          emoji: "", accountType: nil, amount: list.reduce(0) { $0 + $1.amount },
                          transactions: list, entityKey: key)
        }
        let restItem: AnalyticsItem? = rest.isEmpty ? nil : AnalyticsItem(
            id: AnalyticsItem.unmatchedID, kind: .noValue(field), name: Self.restName(field),
            emoji: "", accountType: nil, amount: rest.reduce(0) { $0 + $1.amount }, transactions: rest)
        return (items, restItem)
    }

    static func restName(_ field: EntityField) -> String {
        switch field {
        case .who:   return "No Who"
        case .place: return "No Place"
        case .tag:   return "No Tags"
        }
    }
}

extension UUID {
    /// The same UUID for the same text, for rows that aren't stored items.
    nonisolated static func stable(_ text: String) -> UUID {
        let bytes = Array(SHA256.hash(data: Data(text.utf8)))
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}
