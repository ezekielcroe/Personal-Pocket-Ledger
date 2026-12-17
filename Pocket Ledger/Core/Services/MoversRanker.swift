//
//  MoversRanker.swift
//  Pocket Ledger
//
//  What Changed: the few things that moved most against their own usual.
//
//  - Compares spending by Category, Who, Place and Tag, plus Income.
//  - Baseline: the previous 6 complete periods (8 for weeks), at least 3
//    with data. One-offs are left out on both sides. While the period is
//    in progress, each past period is cut at the same share elapsed.
//  - Score: robust z = (this period − median) ÷ (1.4826 × MAD), with the
//    scale floored at 10% of the median or a fixed minimum.
//  - Shown: |z| ≥ 2 and a change of more than 2% of typical spending; the
//    top 5 by |z|, ties by the size of the change. Items never seen before
//    are labelled New instead of scored, after the scored ones.
//

import Foundation

nonisolated enum MoverItem: Hashable, Sendable {
    case category(UUID)
    case entity(EntityField, String)
    case income
}

nonisolated struct MoverRow: Identifiable, Sendable {
    let item: MoverItem
    let name: String
    let emoji: String
    let current: Double
    /// Past periods' values, oldest first (cut like-for-like).
    let baseline: [Double]
    let typical: RobustStats.Typical
    /// nil when the item is new.
    let z: Double?
    /// Visits and average ticket, for categories and people.
    let count: Int?
    let typicalCount: Double?
    let average: Double?
    let typicalAverage: Double?

    var id: MoverItem { item }
    var isNew: Bool { z == nil }
    var change: Double { current - typical.median }
}

nonisolated struct MoversResult: Sendable {
    let rows: [MoverRow]
    /// Typical spending for the period (cut like-for-like), for the empty state.
    let typicalSpending: Double
}

nonisolated enum MoversRanker {

    static let threshold = 2.0
    static let maxRows = 5
    /// Floor for the score's scale, in currency units.
    static let minimumScale = 5.0
    /// A change must exceed this share of typical spending.
    static let minimumChangeShare = 0.02

    struct Context: Sendable {
        var categories: [UUID: InsightCategoryInfo]
        var entities: EntityIndex
        /// Current period's share elapsed, or nil when it's complete.
        var shareNow: Double?
        var baselineLimit: Int
    }

    private struct Tally {
        var amount = 0.0
        var count = 0
    }

    static func rank(index: PeriodIndex, context: Context) -> MoversResult? {
        guard let current = index.current else { return nil }
        let baseline = index.baseline(limit: context.baselineLimit)
        guard baseline.filter({ !$0.entries.isEmpty }).count >= 3 else { return nil }

        let cut = context.shareNow ?? 1
        let currentTally = tally(current, through: 1, context: context)
        let pastTallies = baseline.map { tally($0, through: cut, context: context) }
        let earlierKeys = Set(index.buckets.dropLast().flatMap { tally($0, through: 1, context: context).keys })

        let typicalSpending = RobustStats.median(pastTallies.map { $0.spending }) ?? 0
        let minimumChange = minimumChangeShare * typicalSpending

        let keys = Set(currentTally.items.keys).union(pastTallies.flatMap(\.items.keys))
        var rows: [MoverRow] = []
        for key in keys {
            let now = currentTally.items[key] ?? Tally()
            let past = pastTallies.map { $0.items[key] ?? Tally() }
            let values = past.map(\.amount)
            guard let typical = RobustStats.typical(values),
                  abs(now.amount - typical.median) > minimumChange else { continue }

            let isNew = values.allSatisfy { $0 == 0 } && !earlierKeys.contains(key)
            var z: Double?
            if !isNew {
                guard let score = RobustStats.robustZ(now.amount, baseline: values, minimumScale: minimumScale),
                      abs(score) >= threshold else { continue }
                z = score
            } else if now.amount <= 0 {
                continue
            }

            let tracksVisits: Bool
            switch key {
            case .category, .entity(.who, _): tracksVisits = true
            default: tracksVisits = false
            }
            let pastWithVisits = past.filter { $0.count > 0 }
            let (name, emoji) = label(key, context: context)
            rows.append(MoverRow(
                item: key, name: name, emoji: emoji,
                current: now.amount, baseline: values, typical: typical, z: z,
                count: tracksVisits ? now.count : nil,
                typicalCount: tracksVisits ? RobustStats.median(past.map { Double($0.count) }) : nil,
                average: tracksVisits && now.count > 0 ? now.amount / Double(now.count) : nil,
                typicalAverage: tracksVisits ? RobustStats.median(pastWithVisits.map { $0.amount / Double($0.count) }) : nil
            ))
        }

        let scored = rows.filter { !$0.isNew }.sorted {
            let a = abs($0.z ?? 0), b = abs($1.z ?? 0)
            return a != b ? a > b : abs($0.change) > abs($1.change)
        }
        let new = rows.filter(\.isNew).sorted { $0.current > $1.current }
        return MoversResult(rows: Array((scored + new).prefix(maxRows)), typicalSpending: typicalSpending)
    }

    // MARK: Tallies

    private struct PeriodTally {
        var items: [MoverItem: Tally] = [:]
        var spending = 0.0
        var keys: Set<MoverItem> { Set(items.keys) }
    }

    private static func tally(_ bucket: PeriodIndex.Bucket, through share: Double, context: Context) -> PeriodTally {
        var result = PeriodTally()
        for entry in bucket.entries where entry.share <= share {
            let amount = entry.tx.amount.double
            if entry.roles.contains(.income) {
                result.items[.income, default: Tally()].amount += amount
                result.items[.income, default: Tally()].count += 1
            }
            guard entry.roles.contains(.spending), !entry.roles.contains(.oneOff) else { continue }
            result.spending += amount
            result.items[.category(entry.tx.categoryID), default: Tally()].amount += amount
            result.items[.category(entry.tx.categoryID), default: Tally()].count += 1
            for field in EntityField.allCases {
                for key in Set(EntityIndex.values(of: entry.tx, field).map(\.key))
                where context.entities.qualifies(key, in: field) {
                    result.items[.entity(field, key), default: Tally()].amount += amount
                    result.items[.entity(field, key), default: Tally()].count += 1
                }
            }
        }
        return result
    }

    private static func label(_ item: MoverItem, context: Context) -> (String, String) {
        switch item {
        case .category(let id):
            let info = context.categories[id]
            return (info?.name ?? "Uncategorized", info?.emoji ?? "")
        case .entity(let field, let key):
            return (context.entities.text(for: key, in: field), "")
        case .income:
            return ("Income", "")
        }
    }

    // MARK: Headline

    /// The one sentence about the top mover, e.g. "Food is 40% above your
    /// usual pace, mostly from more visits." Nil for a new item.
    static func headline(for row: MoverRow, isInProgress: Bool) -> String? {
        guard !row.isNew, row.typical.median > 0 else { return nil }
        let percent = Int((abs(row.change) / row.typical.median * 100).rounded())
        guard percent > 0 else { return nil }
        let direction = row.change > 0 ? "above" : "below"
        let usual = isInProgress ? "your usual pace" : "usual"
        var sentence = "\(row.name) is \(percent)% \(direction) \(usual)"

        if let count = row.count, let typicalCount = row.typicalCount, typicalCount > 0,
           let average = row.average, let typicalAverage = row.typicalAverage, typicalAverage > 0, count > 0 {
            let visits = log(Double(count) / typicalCount)
            let ticket = log(average / typicalAverage)
            if abs(visits) >= abs(ticket) {
                sentence += visits > 0 ? ", mostly from more visits" : ", mostly from fewer visits"
            } else {
                sentence += ticket > 0 ? ", mostly from bigger purchases" : ", mostly from smaller purchases"
            }
        }
        return sentence + "."
    }
}
