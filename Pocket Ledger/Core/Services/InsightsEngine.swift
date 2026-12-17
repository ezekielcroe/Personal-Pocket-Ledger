//
//  InsightsEngine.swift
//  Pocket Ledger
//
//  All Insights arithmetic, as pure functions over a snapshot. Runs off the
//  main thread.
//
//  Concurrency note: the project's Default Actor Isolation is MainActor, so
//  every type here is explicitly `nonisolated`, and the snapshot carries
//  only plain stored values. Model computed properties such as
//  `Account.accountType` are main-actor isolated, so InsightsViewModel
//  resolves them on the main actor while building `InsightsInput`.
//
//  How money is counted (the Four Pillars):
//  - Income      regular inflows
//  - Spent       regular outflows, split into typical and one-offs (outliers)
//  - Saved       transfers into Goal accounts, minus transfers out of Goals
//  - Debt paid   transfers into Debt accounts
//  - Left over   income − spent − saved − debt paid
//  Transfers are recognised structurally (a linked pair), never by category
//  name (see FlowClassifier). Reconciliation plugs are left out of every
//  figure and reported separately under "trust".
//
//  The modules each card reads from:
//  PeriodIndex (one pass over history) → WaterfallBuilder, RatesBuilder,
//  PaceModel, MoversRanker, ItemDetailBuilder; EntityIndex for Who, Place
//  and Tag; RecurringDetector for bills; RobustStats underneath.
//

import Foundation

// MARK: - Input

nonisolated struct InsightFilters: Sendable, Equatable {
    var excludedAccountIDs: Set<UUID> = []
    var excludedCategoryIDs: Set<UUID> = []
    var excludeOutliers = false
    var minimumAmount: Decimal? = nil
    var maximumAmount: Decimal? = nil

    var isEmpty: Bool {
        excludedAccountIDs.isEmpty && excludedCategoryIDs.isEmpty &&
        !excludeOutliers && minimumAmount == nil && maximumAmount == nil
    }
}

nonisolated struct InsightPeriod: Sendable {
    let interval: DateInterval
    let label: String
    /// The period containing "now"; its figures are still growing.
    let isInProgress: Bool
}

/// The period size on screen, as plain data for the engine.
nonisolated enum InsightPeriodKind: Sendable {
    case week, month, year, allTime
}

nonisolated struct InsightCategoryInfo: Sendable {
    let name: String
    let emoji: String
}

nonisolated struct InsightBucketInfo: Sendable {
    let id: UUID
    let name: String
    /// Parsed with RemarkMatcher.
    let terms: [RemarkTerm]
}

/// Everything the engine needs, resolved on the main actor.
nonisolated struct InsightsInput: Sendable {
    var transactions: [Transaction]
    var filters: InsightFilters
    var breakdownMode: BreakdownMode
    /// true = spending view, false = income view.
    var showsSpending: Bool

    var accountTypes: [UUID: AccountType]
    var accountNames: [UUID: String]
    var activeAccountIDs: Set<UUID>
    var lastReconciled: [UUID: Date]
    var categories: [UUID: InsightCategoryInfo]
    var plugCategoryIDs: Set<UUID>
    /// Each grouped account's outermost (top-level) group.
    var topLevelGroupOfAccount: [UUID: UUID]
    var groupNames: [UUID: String]
    var buckets: [InsightBucketInfo]

    var current: DateInterval
    /// Oldest first, ending with the period on screen. For All Time, the
    /// recent calendar months the trend shows.
    var periods: [InsightPeriod]
    var now: Date
    var periodKind: InsightPeriodKind = .month
    /// A Goal or Debt account exists, so the waterfall shows the column
    /// even when it's zero.
    var showsSaved = false
    var showsDebt = false
    /// Periods the trend draws, including the one on screen.
    var trendCount = 6
}

// MARK: - Results

nonisolated struct PillarFlows: Sendable, Equatable {
    var income: Decimal = 0
    var spentTypical: Decimal = 0
    var spentOneOff: Decimal = 0
    var savedIn: Decimal = 0
    var savedOut: Decimal = 0
    var debtPaid: Decimal = 0

    var spent: Decimal { spentTypical + spentOneOff }
    var savedNet: Decimal { savedIn - savedOut }
    var leftOver: Decimal { income - spent - savedNet - debtPaid }
    var isEmpty: Bool { income == 0 && spent == 0 && savedIn == 0 && savedOut == 0 && debtPaid == 0 }
}

/// The transactions behind each pillar figure, for drill-downs.
nonisolated struct PillarDetail: Sendable {
    var income: [Transaction] = []
    var spending: [Transaction] = []
    var oneOffs: [Transaction] = []
    /// Inflow legs of transfers into (or out of) Goals.
    var saving: [Transaction] = []
    /// Inflow legs of transfers into Debt accounts.
    var debt: [Transaction] = []
}

nonisolated struct TrustSummary: Sendable {
    /// Accounts used this period that haven't been verified in 30+ days
    /// (the red traffic light), sorted by name.
    var overdueAccountNames: [String] = []
    var plugTotal: Decimal = 0
    var plugTransactions: [Transaction] = []

    var hasConcerns: Bool { !overdueAccountNames.isEmpty || !plugTransactions.isEmpty }
}

nonisolated enum AnalyticsItemKind: Hashable, Sendable {
    case category, account, group, bucket, who, place, tag
    /// Spending on accounts in no group.
    case ungrouped
    /// Spending no bucket caught.
    case unmatched
    /// Spending with no qualifying Who, Place or Tag.
    case noValue(EntityField)
}

nonisolated struct AnalyticsItem: Identifiable, Sendable {
    static let ungroupedID = UUID(uuidString: "00000000-0000-0000-0000-00000000A001")!
    static let unmatchedID = UUID(uuidString: "00000000-0000-0000-0000-00000000A002")!

    let id: UUID
    let kind: AnalyticsItemKind
    let name: String
    /// Category emoji; empty for other kinds (the view picks an icon).
    let emoji: String
    /// For account rows, so the view can tint and icon by type.
    let accountType: AccountType?
    let amount: Decimal
    let transactions: [Transaction]
    /// For Who, Place and Tag rows: the comparison key of the value.
    var entityKey: String? = nil

    var count: Int { transactions.count }
    var average: Decimal { transactions.isEmpty ? 0 : amount / Decimal(transactions.count) }

    /// The key its detail screen opens with; nil for catch-all rows.
    var itemKey: InsightItemKey? {
        switch kind {
        case .category: return .category(id)
        case .account:  return .account(id)
        case .group:    return .group(id)
        case .bucket:   return .bucket(id)
        case .who:      return entityKey.map { .entity(.who, $0) }
        case .place:    return entityKey.map { .entity(.place, $0) }
        case .tag:      return entityKey.map { .entity(.tag, $0) }
        case .ungrouped, .unmatched, .noValue: return nil
        }
    }
}

/// One period of the trend: its flows, with and without one-offs.
nonisolated struct PeriodSummary: Identifiable, Sendable {
    let label: String
    let interval: DateInterval
    let isInProgress: Bool
    let hasHistory: Bool
    let flows: PillarFlows
    var id: Date { interval.start }
}

nonisolated struct InsightsResult: Sendable {
    var flows = PillarFlows()
    var detail = PillarDetail()
    var breakdown: [AnalyticsItem] = []
    /// Bar scale: the period total, or the largest row for modes whose rows
    /// overlap (a shared total would misstate their shares).
    var breakdownScale: Decimal = 0
    var breakdownShowsPercentages = true
    /// Which detail fields have any data, for the breakdown modes.
    var entityFieldsWithData: Set<EntityField> = []

    var waterfall: [WaterfallColumn] = []
    var rates: [RateRow] = []
    /// The savings rate's usual range, for the savings sentence.
    var savingsRange: RobustStats.Typical?

    /// The trend's periods, oldest first, ending with the one on screen.
    var trend: [PeriodSummary] = []
    /// Typical value of each flow in earlier complete periods (one-offs
    /// left out); missing below three periods.
    var trendTypical: [WaterfallKind: RobustStats.Typical] = [:]

    var pace: PaceResult?
    var movers: MoversResult?
    var bills: [RecurringBill] = []
    var billsMonthlyTotal: Decimal = 0
    /// Spending per day of the period on screen, for the heatmap.
    var dailySpending: [Date: Decimal] = [:]

    var trust = TrustSummary()

    static let empty = InsightsResult()
}

// MARK: - Engine

nonisolated enum InsightsEngine {

    /// Earlier periods the trend's typical band and the rates use.
    static let baselineLimit = 12

    static func compute(_ input: InsightsInput) -> InsightsResult {
        let classifier = FlowClassifier(input)
        let current = scan(input, classifier: classifier)
        let entities = EntityIndex(transactions: input.transactions)

        var result = InsightsResult()
        result.flows = current.flows
        result.detail = current.detail
        result.entityFieldsWithData = Set(EntityField.allCases.filter { entities.hasData(for: $0) })

        let breakdown = makeBreakdown(current.eligible, input: input, entities: entities)
        result.breakdown = breakdown.items
        result.breakdownScale = breakdown.scale
        result.breakdownShowsPercentages = breakdown.showsPercentages

        // One pass over history, shared by the cards below.
        let index = PeriodIndex(transactions: input.transactions, periods: input.periods, classifier: classifier)
        let earlier = index.baseline(limit: baselineLimit).map(\.flows)

        result.waterfall = WaterfallBuilder.columns(current.flows, showsSaved: input.showsSaved,
                                                    showsDebt: input.showsDebt)
        result.rates = RatesBuilder.rows(current.flows, baseline: earlier,
                                         showsSaved: input.showsSaved, showsDebt: input.showsDebt)
        result.savingsRange = RatesBuilder.savingsRange(baseline: earlier)

        result.trend = index.buckets.suffix(input.trendCount).map {
            PeriodSummary(label: $0.period.label, interval: $0.interval, isInProgress: $0.period.isInProgress,
                          hasHistory: $0.hasHistory, flows: $0.flows)
        }
        let typicalFlows = earlier.map(\.excludingOneOffs)
        for kind in [WaterfallKind.spent, .income, .saved, .debtPaid, .leftOver] {
            let values = typicalFlows.map { ItemDetailBuilder.value(of: kind, in: $0) }
            result.trendTypical[kind] = RobustStats.typical(values)
        }

        if input.periodKind != .allTime, let bucket = index.current {
            let shareNow = bucket.period.isInProgress && bucket.interval.duration > 0
                ? input.now.timeIntervalSince(bucket.interval.start) / bucket.interval.duration : nil
            if let shareNow {
                result.pace = PaceModel.compute(current: bucket, baseline: index.baseline(limit: baselineLimit),
                                                shareNow: shareNow, samples: paceSamples(input))
            }
            let context = MoversRanker.Context(categories: input.categories, entities: entities,
                                               shareNow: shareNow,
                                               baselineLimit: input.periodKind == .week ? 8 : 6)
            result.movers = MoversRanker.rank(index: index, context: context)
        }

        let spending = input.transactions.filter {
            $0.date <= input.now && classifier.roles(of: $0).contains(.spending)
        }
        result.bills = RecurringDetector.detect(spending, now: input.now)
        result.billsMonthlyTotal = RecurringDetector.monthlyTotal(result.bills)

        let calendar = Calendar.current
        for tx in current.detail.spending {
            result.dailySpending[calendar.startOfDay(for: tx.date), default: 0] += tx.amount
        }

        result.trust = trust(input)
        return result
    }

    /// Points across the period for the pace chart: one per day for weeks
    /// and months, two per month for years.
    static func paceSamples(_ input: InsightsInput) -> Int {
        switch input.periodKind {
        case .week:  return 7
        case .year:  return 24
        case .month, .allTime:
            let days = Calendar.current.dateComponents([.day], from: input.current.start, to: input.current.end).day
            return max(days ?? 30, 1)
        }
    }

    // MARK: - Scan

    private struct Scan {
        var flows = PillarFlows()
        var detail = PillarDetail()
        /// Regular transactions of the Spending/Income view, for breakdowns.
        var eligible: [Transaction] = []
    }

    /// The period on screen, with the transactions behind each figure.
    private static func scan(_ input: InsightsInput, classifier: FlowClassifier) -> Scan {
        var s = Scan()
        for tx in input.transactions where input.current.contains(tx.date) {
            let roles = classifier.roles(of: tx)
            guard !roles.isEmpty else { continue }
            s.flows.add(tx.amount, roles: roles)
            if !roles.isDisjoint(with: [.savedIn, .savedOut]) { s.detail.saving.append(tx) }
            if roles.contains(.debtPaid) { s.detail.debt.append(tx) }
            if roles.contains(.income) {
                s.detail.income.append(tx)
                if !input.showsSpending { s.eligible.append(tx) }
            }
            if roles.contains(.spending) {
                s.detail.spending.append(tx)
                if roles.contains(.oneOff) { s.detail.oneOffs.append(tx) }
                if input.showsSpending { s.eligible.append(tx) }
            }
        }
        return s
    }

    // MARK: - Breakdown

    private static func makeBreakdown(_ eligible: [Transaction], input: InsightsInput, entities: EntityIndex)
        -> (items: [AnalyticsItem], scale: Decimal, showsPercentages: Bool) {

        let total = eligible.reduce(Decimal(0)) { $0 + $1.amount }

        func grouped(by key: (Transaction) -> UUID?) -> (groups: [UUID: [Transaction]], rest: [Transaction]) {
            var groups: [UUID: [Transaction]] = [:]
            var rest: [Transaction] = []
            for tx in eligible {
                if let k = key(tx) { groups[k, default: []].append(tx) } else { rest.append(tx) }
            }
            return (groups, rest)
        }

        func sum(_ list: [Transaction]) -> Decimal { list.reduce(Decimal(0)) { $0 + $1.amount } }

        var items: [AnalyticsItem] = []
        var pseudo: AnalyticsItem?
        var showsPercentages = true

        switch input.breakdownMode {
        case .category:
            for (id, list) in grouped(by: { $0.categoryID }).groups {
                let info = input.categories[id]
                items.append(AnalyticsItem(id: id, kind: .category, name: info?.name ?? "Uncategorized",
                                           emoji: info?.emoji ?? "", accountType: nil,
                                           amount: sum(list), transactions: list))
            }

        case .account:
            for (id, list) in grouped(by: { $0.accountID }).groups {
                items.append(AnalyticsItem(id: id, kind: .account, name: input.accountNames[id] ?? "Unknown",
                                           emoji: "", accountType: input.accountTypes[id],
                                           amount: sum(list), transactions: list))
            }

        case .group:
            let split = grouped(by: { input.topLevelGroupOfAccount[$0.accountID] })
            for (id, list) in split.groups {
                items.append(AnalyticsItem(id: id, kind: .group, name: input.groupNames[id] ?? "Group",
                                           emoji: "", accountType: nil,
                                           amount: sum(list), transactions: list))
            }
            if !split.rest.isEmpty {
                pseudo = AnalyticsItem(id: AnalyticsItem.ungroupedID, kind: .ungrouped, name: "Ungrouped",
                                       emoji: "", accountType: nil,
                                       amount: sum(split.rest), transactions: split.rest)
            }

        case .bucket:
            // Buckets overlap: one transaction can feed several, so rows are
            // absolute totals rather than shares of a whole.
            showsPercentages = false
            var unmatched: [Transaction] = []
            var byBucket: [UUID: [Transaction]] = [:]
            for tx in eligible {
                var matchedAny = false
                let tokens = RemarkMatcher.tokens(of: tx) // once per transaction
                for bucket in input.buckets where RemarkMatcher.matches(tokens, anyOf: bucket.terms) {
                    byBucket[bucket.id, default: []].append(tx)
                    matchedAny = true
                }
                if !matchedAny { unmatched.append(tx) }
            }
            for bucket in input.buckets {
                guard let list = byBucket[bucket.id] else { continue }
                items.append(AnalyticsItem(id: bucket.id, kind: .bucket, name: bucket.name,
                                           emoji: "", accountType: nil,
                                           amount: sum(list), transactions: list))
            }
            if !unmatched.isEmpty {
                pseudo = AnalyticsItem(id: AnalyticsItem.unmatchedID, kind: .unmatched, name: "Unmatched",
                                       emoji: "", accountType: nil,
                                       amount: sum(unmatched), transactions: unmatched)
            }

        case .who, .place, .tag:
            // One transaction can name several people or tags, so these
            // overlap like buckets.
            showsPercentages = false
            let field: EntityField = input.breakdownMode == .who ? .who
                : input.breakdownMode == .place ? .place : .tag
            let split = entities.breakdown(eligible, field: field)
            items = split.items
            pseudo = split.rest
        }

        // Largest first, ties by name; the catch-all row always goes last.
        items.sort { $0.amount != $1.amount ? $0.amount > $1.amount
                     : $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        if let pseudo { items.append(pseudo) }

        let scale = showsPercentages ? total : (items.map(\.amount).max() ?? 0)
        return (items, scale, showsPercentages)
    }

    // MARK: - Trust

    private static func trust(_ input: InsightsInput) -> TrustSummary {
        var summary = TrustSummary()
        var usedAccounts = Set<UUID>()

        for tx in input.transactions where input.current.contains(tx.date) {
            guard !input.filters.excludedAccountIDs.contains(tx.accountID) else { continue }
            usedAccounts.insert(tx.accountID)
            if tx.linkedTransactionID == nil, input.plugCategoryIDs.contains(tx.categoryID) {
                summary.plugTotal += tx.amount
                summary.plugTransactions.append(tx)
            }
        }

        // Same rule as the red traffic light: 30+ days since verified, or never.
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: input.now)
        summary.overdueAccountNames = usedAccounts
            .filter { input.activeAccountIDs.contains($0) }
            .filter { id in
                guard let date = input.lastReconciled[id] else { return true }
                let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: today).day ?? 0
                return days >= 30
            }
            .compactMap { input.accountNames[$0] }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }

        summary.plugTransactions.sort { $0.date > $1.date }
        return summary
    }
}
