//
//  GroupSummaryBuilder.swift
//  Pocket Ledger
//
//  A small Insights card for each section of the Transactions tab: money
//  in and out, where most of the spending went, and, for sections that
//  cover a whole day or month, how the spending compares with a usual one.
//  Archived transactions get none.
//
//  Income and spending use Insights' FlowClassifier, so the figures agree
//  with the Insights tab: transfers and reconciliation plugs are left out.
//  Pure, so it runs off the main thread with the grouping and is tested.
//

import Foundation

nonisolated struct GroupSummary: Sendable, Equatable {
    var income: Decimal = 0
    var spent: Decimal = 0
    /// Transactions that made up `income` or `spent`.
    var count = 0
    /// Up to three categories with the most spending, largest first.
    var topSpending: [Share] = []
    var comparison: Comparison?

    var leftOver: Decimal { income - spent }

    struct Share: Sendable, Equatable, Identifiable {
        let categoryID: UUID
        let amount: Decimal
        let count: Int
        var id: UUID { categoryID }
    }

    /// Spending against the median of recent whole days or months, one-offs
    /// left out of both.
    struct Comparison: Sendable, Equatable {
        enum Unit: String, Sendable { case day, month }
        let unit: Unit
        let spent: Double
        let usual: Double

        var difference: Double { spent - usual }
        /// Within 10% of usual (or a currency unit), it reads as "about usual".
        var isAboutUsual: Bool { abs(difference) < max(usual * 0.1, 1) }
    }
}

nonisolated enum GroupSummaryBuilder {

    /// Days in the baseline for a usual day, and months for a usual month.
    static let baselineDays = 56
    static let baselineMonths = 6

    static func summaries(for groups: [TransactionGrouper.Group],
                          allTransactions: [Transaction],
                          accountTypes: [UUID: AccountType],
                          plugCategoryIDs: Set<UUID>,
                          now: Date = Date(),
                          calendar: Calendar = .current) -> [TransactionGrouper.GroupID: GroupSummary] {
        let classifier = FlowClassifier(accountTypes: accountTypes, plugCategoryIDs: plugCategoryIDs,
                                        transactions: allTransactions)
        let earliest = allTransactions.map(\.date).min()
        var result: [TransactionGrouper.GroupID: GroupSummary] = [:]

        for group in groups {
            guard group.period != .archived else { continue }
            var summary = GroupSummary()
            var byCategory: [UUID: (amount: Decimal, count: Int)] = [:]
            for tx in group.transactions {
                let roles = classifier.roles(of: tx)
                if roles.contains(.income) {
                    summary.income += tx.amount
                    summary.count += 1
                } else if roles.contains(.spending) {
                    summary.spent += tx.amount
                    summary.count += 1
                    byCategory[tx.categoryID, default: (0, 0)].amount += tx.amount
                    byCategory[tx.categoryID, default: (0, 0)].count += 1
                }
            }
            summary.topSpending = byCategory
                .map { GroupSummary.Share(categoryID: $0.key, amount: $0.value.amount, count: $0.value.count) }
                .sorted { $0.amount != $1.amount ? $0.amount > $1.amount : $0.categoryID.uuidString < $1.categoryID.uuidString }
                .prefix(3)
                .map { $0 }
            summary.comparison = comparison(for: group, classifier: classifier, all: allTransactions,
                                            earliest: earliest, now: now, calendar: calendar)
            result[group.id] = summary
        }
        return result
    }

    // MARK: - Comparison

    /// Only for sections that are one whole, finished day (Yesterday) or
    /// month (the two months before this one). Today is still running, and
    /// This Week and This Month are slices, so nothing fair to compare.
    static func comparison(for group: TransactionGrouper.Group, classifier: FlowClassifier,
                           all: [Transaction], earliest: Date?, now: Date,
                           calendar: Calendar) -> GroupSummary.Comparison? {
        guard let earliest else { return nil }
        let interval: DateInterval
        let unit: GroupSummary.Comparison.Unit
        let baseline: [DateInterval]

        switch group.period {
        case .yesterday:
            let startOfToday = calendar.startOfDay(for: now)
            guard let start = calendar.date(byAdding: .day, value: -1, to: startOfToday) else { return nil }
            interval = DateInterval(start: start, end: startOfToday)
            unit = .day
            baseline = (1...baselineDays).compactMap { back in
                guard let dayStart = calendar.date(byAdding: .day, value: -back, to: start),
                      let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return nil }
                return DateInterval(start: dayStart, end: dayEnd)
            }
        case .lastMonth(let date), .twoMonthsAgo(let date):
            guard let month = calendar.dateInterval(of: .month, for: date) else { return nil }
            interval = month
            unit = .month
            baseline = (1...baselineMonths).compactMap { back in
                calendar.date(byAdding: .month, value: -back, to: month.start)
                    .flatMap { calendar.dateInterval(of: .month, for: $0) }
            }
        default:
            return nil
        }

        // Only periods that start after the first transaction ever recorded;
        // earlier ones would read as zero spending rather than no data.
        let usable = baseline.filter { $0.start >= calendar.startOfDay(for: earliest) }
        let needed = unit == .day ? baselineDays / 2 : 3
        guard usable.count >= needed else { return nil }

        func typicalSpending(in range: DateInterval) -> Double {
            all.reduce(Decimal.zero) { total, tx in
                guard tx.date >= range.start, tx.date < range.end else { return total }
                let roles = classifier.roles(of: tx)
                guard roles.contains(.spending), !roles.contains(.oneOff) else { return total }
                return total + tx.amount
            }.double
        }

        guard let usual = RobustStats.median(usable.map(typicalSpending)) else { return nil }
        return GroupSummary.Comparison(unit: unit, spent: typicalSpending(in: interval), usual: usual)
    }
}

extension FlowClassifier {
    /// Without Insights' filters: everything counts as recorded.
    nonisolated init(accountTypes: [UUID: AccountType], plugCategoryIDs: Set<UUID>, transactions: [Transaction]) {
        self.filters = InsightFilters()
        self.accountTypes = accountTypes
        self.plugCategoryIDs = plugCategoryIDs
        self.byID = Dictionary(transactions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }
}
