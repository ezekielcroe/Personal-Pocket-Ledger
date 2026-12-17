//
//  ItemDetailBuilder.swift
//  Pocket Ledger
//
//  The figures behind one item over a window of periods: a category, an
//  account, a person, a tag, a bucket or a whole flow. Computed on demand
//  when its screen opens.
//
//  - Per period: the amount, the number of transactions and the average.
//  - Typical: median and 25th–75th percentile of earlier complete periods
//    in the window, one-offs left out.
//  - Same period last year, for months, once there are 13 months.
//  - Drift: a Theil–Sen slope over the window's complete periods, shown
//    when 70% of pairwise slopes agree on its sign (6 periods minimum).
//

import Foundation

/// Something on the Insights page that can open its own detail screen.
nonisolated enum InsightItemKey: Hashable, Sendable {
    case category(UUID)
    case account(UUID)
    case group(UUID)
    case bucket(UUID)
    case entity(EntityField, String)
    case flow(WaterfallKind)
}

nonisolated struct ItemDetailResult: Sendable {
    struct Point: Identifiable, Sendable {
        let label: String
        let interval: DateInterval
        let isInProgress: Bool
        let amount: Double
        /// Without one-offs, for the typical band.
        let typicalAmount: Double
        let count: Int
        var average: Double? { count > 0 ? amount / Double(count) : nil }
        /// The same period a year earlier (months only).
        var lastYear: Double?
        var id: Date { interval.start }
    }

    let points: [Point]
    let typical: RobustStats.Typical?
    let typicalCount: Double?
    let typicalAverage: Double?
    /// Change per period, when it's clear of noise.
    let drift: Double?
    /// The transactions behind the period on screen, newest first.
    let transactions: [Transaction]

    static let empty = ItemDetailResult(points: [], typical: nil, typicalCount: nil, typicalAverage: nil,
                                        drift: nil, transactions: [])
}

nonisolated enum ItemDetailBuilder {

    static let driftMinimum = 6
    static let driftAgreement = 0.7

    /// - Parameters:
    ///   - periods: oldest first, ending with the period on screen. For
    ///     months, include 12 extra at the front for "last year".
    ///   - window: how many of the last periods to chart.
    static func build(_ key: InsightItemKey, input: InsightsInput, periods: [InsightPeriod],
                      window: Int, showsLastYear: Bool) -> ItemDetailResult {
        let classifier = FlowClassifier(input)
        let index = PeriodIndex(transactions: input.transactions, periods: periods, classifier: classifier)
        let terms = input.buckets.first { if case .bucket(let id) = key { return $0.id == id } else { return false } }?.terms

        var all: [ItemDetailResult.Point] = []
        for bucket in index.buckets {
            var amount = 0.0, typicalAmount = 0.0, count = 0
            if case .flow(let kind) = key {
                amount = value(of: kind, in: bucket.flows)
                typicalAmount = value(of: kind, in: bucket.flows.excludingOneOffs)
                count = bucket.entries.filter { contributes($0, to: kind) }.count
            } else {
                for entry in bucket.entries where matches(entry, key, input: input, terms: terms) {
                    amount += entry.tx.amount.double
                    if !entry.roles.contains(.oneOff) { typicalAmount += entry.tx.amount.double }
                    count += 1
                }
            }
            all.append(.init(label: bucket.period.label, interval: bucket.interval,
                             isInProgress: bucket.period.isInProgress, amount: amount,
                             typicalAmount: typicalAmount, count: count))
        }

        if showsLastYear {
            for i in all.indices where i >= 12 && index.buckets[i - 12].hasHistory {
                all[i].lastYear = all[i - 12].amount
            }
        }

        let points = Array(all.suffix(window))
        let shownBuckets = Array(index.buckets.suffix(window))
        let earlier = zip(points, shownBuckets).dropLast()
            .filter { !$0.0.isInProgress && $0.1.hasHistory }.map(\.0)

        var drift: Double?
        let complete = zip(points, shownBuckets).filter { !$0.0.isInProgress && $0.1.hasHistory }.map(\.0.amount)
        if complete.count >= driftMinimum, let fit = RobustStats.theilSen(complete),
           fit.agreement >= driftAgreement, fit.slope != 0 {
            drift = fit.slope
        }

        var transactions: [Transaction] = []
        if let current = index.current {
            transactions = current.entries.filter { entry in
                if case .flow(let kind) = key { return contributes(entry, to: kind) }
                return matches(entry, key, input: input, terms: terms)
            }.map(\.tx).sorted { $0.date > $1.date }
        }

        let withVisits = earlier.filter { $0.count > 0 }
        return ItemDetailResult(
            points: points,
            typical: RobustStats.typical(earlier.map(\.typicalAmount)),
            typicalCount: earlier.count >= 3 ? RobustStats.median(earlier.map { Double($0.count) }) : nil,
            typicalAverage: withVisits.count >= 3 ? RobustStats.median(withVisits.compactMap(\.average)) : nil,
            drift: drift,
            transactions: transactions)
    }

    // MARK: Matching

    /// Regular transactions of the page's Spending/Income view that belong
    /// to the item.
    static func matches(_ entry: PeriodIndex.Entry, _ key: InsightItemKey,
                        input: InsightsInput, terms: [RemarkTerm]?) -> Bool {
        let viewRole: FlowRoles = input.showsSpending ? .spending : .income
        guard entry.roles.contains(viewRole) else { return false }
        let tx = entry.tx
        switch key {
        case .category(let id): return tx.categoryID == id
        case .account(let id):  return tx.accountID == id
        case .group(let id):    return input.topLevelGroupOfAccount[tx.accountID] == id
        case .bucket:           return terms.map { RemarkMatcher.matches(tx, anyOf: $0) } ?? false
        case .entity(let field, let k):
            return EntityIndex.values(of: tx, field).contains { $0.key == k }
        case .flow:             return false
        }
    }

    static func value(of kind: WaterfallKind, in flows: PillarFlows) -> Double {
        switch kind {
        case .income:    return flows.income.double
        case .spent:     return flows.spent.double
        case .fromGoals: return flows.savedOut.double
        case .saved:     return flows.savedNet.double
        case .debtPaid:  return flows.debtPaid.double
        case .leftOver:  return flows.leftOver.double
        }
    }

    static func contributes(_ entry: PeriodIndex.Entry, to kind: WaterfallKind) -> Bool {
        switch kind {
        case .income:    return entry.roles.contains(.income)
        case .spent:     return entry.roles.contains(.spending)
        case .fromGoals: return entry.roles.contains(.savedOut)
        case .saved:     return !entry.roles.isDisjoint(with: [.savedIn, .savedOut])
        case .debtPaid:  return entry.roles.contains(.debtPaid)
        case .leftOver:  return false
        }
    }
}
