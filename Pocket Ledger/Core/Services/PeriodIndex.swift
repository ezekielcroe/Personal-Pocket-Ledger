//
//  PeriodIndex.swift
//  Pocket Ledger
//
//  Every transaction assigned to its period in one pass, with each
//  period's Four Pillars totals. Pace, trend, What Changed and item detail
//  all read from it instead of rescanning history once per period.
//

import Foundation

// MARK: - Classification

/// What one transaction contributes to the Four Pillars. A transfer from a
/// Goal into a Debt account is both money taken out of saving and a debt
/// payment, so roles combine.
nonisolated struct FlowRoles: OptionSet, Hashable, Sendable {
    let rawValue: Int
    static let income   = FlowRoles(rawValue: 1 << 0)
    static let spending = FlowRoles(rawValue: 1 << 1)
    static let oneOff   = FlowRoles(rawValue: 1 << 2)
    static let savedIn  = FlowRoles(rawValue: 1 << 3)
    static let savedOut = FlowRoles(rawValue: 1 << 4)
    static let debtPaid = FlowRoles(rawValue: 1 << 5)
}

/// The one place that decides how a transaction counts (see the Four
/// Pillars in InsightsEngine.swift).
nonisolated struct FlowClassifier: Sendable {
    let filters: InsightFilters
    let accountTypes: [UUID: AccountType]
    let plugCategoryIDs: Set<UUID>
    let byID: [UUID: Transaction]

    init(_ input: InsightsInput) {
        filters = input.filters
        accountTypes = input.accountTypes
        plugCategoryIDs = input.plugCategoryIDs
        byID = Dictionary(input.transactions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// Empty when the transaction counts toward nothing (a plug, a filtered
    /// one, the outflow leg of a transfer, or a transfer between ordinary
    /// accounts).
    func roles(of tx: Transaction) -> FlowRoles {
        // Transfers: classify by the inflow (destination) leg only, so a
        // pair is counted once.
        if let linkedID = tx.linkedTransactionID {
            guard case .inflow = tx.type, Self.passes(tx, filters, checkAccount: false) else { return [] }
            let partner = byID[linkedID]
            if filters.excludedAccountIDs.contains(tx.accountID) { return [] }
            if let partner, filters.excludedAccountIDs.contains(partner.accountID) { return [] }

            let destination = accountTypes[tx.accountID]
            let source = partner.flatMap { accountTypes[$0.accountID] }
            var roles: FlowRoles = []
            if Self.isGoal(destination) && !Self.isGoal(source) { roles.insert(.savedIn) }
            else if Self.isGoal(source) && !Self.isGoal(destination) { roles.insert(.savedOut) }
            if Self.isDebt(destination) && !Self.isDebt(source) { roles.insert(.debtPaid) }
            return roles
        }

        // Plugs never count as income or spending.
        if plugCategoryIDs.contains(tx.categoryID) { return [] }
        guard Self.passes(tx, filters, checkAccount: true) else { return [] }
        switch tx.type {
        case .inflow:   return .income
        case .outflow:  return tx.isOutlier ? [.spending, .oneOff] : .spending
        case .transfer: return [] // never stored: transfers are saved as linked legs
        }
    }

    static func passes(_ tx: Transaction, _ f: InsightFilters, checkAccount: Bool) -> Bool {
        if f.excludeOutliers && tx.isOutlier { return false }
        if checkAccount && f.excludedAccountIDs.contains(tx.accountID) { return false }
        if f.excludedCategoryIDs.contains(tx.categoryID) { return false }
        if let min = f.minimumAmount, tx.amount < min { return false }
        if let max = f.maximumAmount, tx.amount > max { return false }
        return true
    }

    private static func isGoal(_ type: AccountType?) -> Bool {
        if case .goal? = type { return true }
        return false
    }

    private static func isDebt(_ type: AccountType?) -> Bool {
        if case .debt? = type { return true }
        return false
    }
}

extension PillarFlows {
    nonisolated mutating func add(_ amount: Decimal, roles: FlowRoles) {
        if roles.contains(.income) { income += amount }
        if roles.contains(.spending) {
            if roles.contains(.oneOff) { spentOneOff += amount } else { spentTypical += amount }
        }
        if roles.contains(.savedIn) { savedIn += amount }
        if roles.contains(.savedOut) { savedOut += amount }
        if roles.contains(.debtPaid) { debtPaid += amount }
    }

    /// The same flows with one-offs left out, for typical values.
    nonisolated var excludingOneOffs: PillarFlows {
        var copy = self
        copy.spentOneOff = 0
        return copy
    }
}

// MARK: - Index

nonisolated struct PeriodIndex: Sendable {

    struct Entry: Sendable {
        let tx: Transaction
        let roles: FlowRoles
        /// Position within its period: 0 at the start, 1 at the end.
        let share: Double
    }

    struct Bucket: Sendable {
        let period: InsightPeriod
        /// False for periods that end before the first transaction; those
        /// are never part of a baseline.
        let hasHistory: Bool
        var flows = PillarFlows()
        /// Everything that counts toward a flow, oldest first.
        var entries: [Entry] = []

        var interval: DateInterval { period.interval }
        var isComplete: Bool { !period.isInProgress }

        /// Flows from the period's start up to `share` of its length, for
        /// like-for-like comparisons with a period in progress.
        func flows(through share: Double) -> PillarFlows {
            var result = PillarFlows()
            for entry in entries where entry.share <= share {
                result.add(entry.tx.amount, roles: entry.roles)
            }
            return result
        }
    }

    /// Oldest first.
    let buckets: [Bucket]

    init(transactions: [Transaction], periods: [InsightPeriod], classifier: FlowClassifier) {
        let sorted = periods.sorted { $0.interval.start < $1.interval.start }
        let firstDate = transactions.map(\.date).min()
        var buckets = sorted.map { period in
            Bucket(period: period, hasHistory: firstDate.map { period.interval.end > $0 } ?? false)
        }
        let starts = sorted.map(\.interval.start)

        for tx in transactions {
            guard let index = Self.periodIndex(of: tx.date, starts: starts),
                  buckets[index].interval.contains(tx.date) else { continue }
            let roles = classifier.roles(of: tx)
            guard !roles.isEmpty else { continue }
            let interval = buckets[index].interval
            let share = interval.duration > 0
                ? tx.date.timeIntervalSince(interval.start) / interval.duration : 0
            buckets[index].flows.add(tx.amount, roles: roles)
            buckets[index].entries.append(Entry(tx: tx, roles: roles, share: share))
        }
        for index in buckets.indices {
            buckets[index].entries.sort { $0.tx.date < $1.tx.date }
        }
        self.buckets = buckets
    }

    /// The last period starting on or before `date` (binary search).
    static func periodIndex(of date: Date, starts: [Date]) -> Int? {
        var low = 0, high = starts.count - 1, found: Int?
        while low <= high {
            let mid = (low + high) / 2
            if starts[mid] <= date {
                found = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return found
    }

    /// The period on screen (the last one).
    var current: Bucket? { buckets.last }

    /// Complete periods before the current one that have history, newest
    /// last, at most `limit` of them.
    func baseline(limit: Int) -> [Bucket] {
        Array(buckets.dropLast().filter { $0.hasHistory && $0.isComplete }.suffix(limit))
    }
}
