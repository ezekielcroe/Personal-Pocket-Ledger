//
//  InsightsViewModel.swift
//  Pocket Ledger
//
//  Owns the Insights page state. Builds a snapshot (InsightsInput) on the
//  main actor, hands it to InsightsEngine on a background task, and
//  publishes the result. A newer calculation always replaces an older one,
//  and the cards keep showing the last result while the next one runs.
//

import Foundation
import Combine
import SwiftUI

@MainActor
class InsightsViewModel: ObservableObject {

    // MARK: - Outputs
    @Published private(set) var result: InsightsResult = .empty
    /// True when a recalculation has run long enough to be noticed; the
    /// cards dim instead of the page showing a spinner.
    @Published private(set) var isStale: Bool = false

    // MARK: - Inputs (View State)
    @Published var timeRange: TimeRange = .thisMonth
    @Published var breakdownMode: BreakdownMode = .category
    /// true = Spending, false = Income. Scopes the breakdown and the
    /// trend's starting flow.
    @Published var showsSpending: Bool = true {
        didSet { if oldValue != showsSpending { trendFlow = showsSpending ? .spent : .income } }
    }
    /// What the Trend card draws. Changing it redraws only that card.
    @Published var trendFlow: WaterfallKind = .spent
    @Published var selectedAnchorDate = Date()

    /// Signed offset from the current period. 0 = now, -1 = previous, -2 = two periods back, etc.
    @Published var periodOffset: Int = 0

    // MARK: - Filters
    @Published var filters = InsightFilters()
    @Published var selectedPresetID: UUID? = nil

    /// The snapshot behind `result`, reused for item detail so it uses
    /// exactly the same period and filters as the page.
    private(set) var lastInput: InsightsInput?
    private var calculationTask: Task<Void, Never>?
    private var staleTask: Task<Void, Never>?

    /// Periods the trend shows, including the current one.
    let trendPeriodCount = 6

    // MARK: - Periods

    private var fiscalStartDay: Int {
        UserDefaults.standard.integer(forKey: "fiscalStartDay")
    }

    private func interval(offset: Int) -> DateInterval {
        timeRange.dateInterval(relativeTo: selectedAnchorDate, fiscalStartDay: fiscalStartDay, offset: offset)
    }

    /// The date interval currently displayed.
    var currentDateInterval: DateInterval { interval(offset: periodOffset) }

    /// "month", "week" or "year", for sentences like "this month".
    var periodNoun: String {
        switch timeRange {
        case .thisWeek:  return "week"
        case .thisMonth: return "month"
        case .thisYear:  return "year"
        case .allTime:   return "period"
        }
    }

    var periodKind: InsightPeriodKind {
        switch timeRange {
        case .thisWeek:  return .week
        case .thisMonth: return .month
        case .thisYear:  return .year
        case .allTime:   return .allTime
        }
    }

    /// The period on screen contains today.
    var isInProgress: Bool { timeRange != .allTime && currentDateInterval.contains(Date()) }

    // MARK: - Period Navigation

    /// Whether a forward arrow should be enabled (can't go past the current period).
    var canGoForward: Bool {
        periodOffset < 0
    }

    /// Whether period navigation makes sense for the selected range.
    var supportsNavigation: Bool {
        timeRange != .allTime
    }

    func goBack() {
        periodOffset -= 1
    }

    func goForward() {
        guard canGoForward else { return }
        periodOffset += 1
    }

    func returnToCurrentPeriod() {
        periodOffset = 0
    }

    /// Moves the page to the trend period starting at `start`.
    func show(periodStarting start: Date) {
        guard supportsNavigation else { return }
        for back in 0..<48 where interval(offset: periodOffset - back).start == start {
            periodOffset -= back
            return
        }
    }

    // MARK: - Calculation

    /// Recalculates in the background. Call when any input changes.
    func calculate(accountStore: AccountStore, transactionStore: TransactionStore) {
        let input = makeInput(accountStore: accountStore, transactionStore: transactionStore)
        lastInput = input

        calculationTask?.cancel()
        staleTask?.cancel()
        // Dim only if the work takes long enough to notice.
        staleTask = Task {
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            withMotion { self.isStale = true }
        }
        calculationTask = Task {
            let computed = await Task.detached(priority: .userInitiated) {
                InsightsEngine.compute(input)
            }.value
            guard !Task.isCancelled else { return }
            self.staleTask?.cancel()
            self.result = computed
            if self.isStale { withMotion { self.isStale = false } }
        }
    }

    /// One item's figures over `window` periods ending at the period on
    /// screen, with the page's filters.
    func itemDetail(_ key: InsightItemKey, window: Int) async -> ItemDetailResult {
        guard var input = lastInput else { return .empty }
        // Months get 12 extra periods for "same month last year".
        let showsLastYear = timeRange == .thisMonth
        input.periods = historyPeriods(count: window + (showsLastYear ? 12 : 0), now: Date(),
                                       labelsYear: window > 6)
        let periods = input.periods
        return await Task.detached(priority: .userInitiated) {
            ItemDetailBuilder.build(key, input: input, periods: periods, window: window,
                                    showsLastYear: showsLastYear)
        }.value
    }

    // MARK: - Presets

    func apply(_ preset: InsightPreset) {
        filters = preset.filters
        if let mode = preset.breakdownMode { breakdownMode = mode }
        if let showsIncome = preset.showsIncome { showsSpending = !showsIncome }
        selectedPresetID = preset.id
    }

    func resetFilters() {
        filters = InsightFilters()
        selectedPresetID = nil
    }

    // MARK: - Snapshot

    /// Resolves everything main-actor isolated (computed model properties,
    /// group membership, period dates) into plain values for the engine.
    private func makeInput(accountStore: AccountStore, transactionStore: TransactionStore) -> InsightsInput {
        let accounts = accountStore.accounts
        let groups = accountStore.accountGroups
        let categories = transactionStore.categories
        let now = Date()

        // Groups: only top-level groups get a row; a nested group's accounts
        // roll up into its outermost parent. First group wins if an account
        // sits in two top-level groups, so every dollar lands in one row.
        let nestedGroupIDs = Set(groups.flatMap { $0.memberIDs })
        var topLevelGroupOfAccount: [UUID: UUID] = [:]
        for group in groups where !nestedGroupIDs.contains(group.id) {
            for accountID in group.allAccountIDs(in: groups, accounts: accounts)
            where topLevelGroupOfAccount[accountID] == nil {
                topLevelGroupOfAccount[accountID] = group.id
            }
        }

        let active = accounts.filter { !$0.isArchived }
        return InsightsInput(
            transactions: transactionStore.transactions,
            filters: filters,
            breakdownMode: breakdownMode,
            showsSpending: showsSpending,
            accountTypes: Dictionary(accounts.map { ($0.id, $0.accountType) }, uniquingKeysWith: { a, _ in a }),
            accountNames: Dictionary(accounts.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a }),
            activeAccountIDs: Set(active.map { $0.id }),
            lastReconciled: Dictionary(accounts.compactMap { account in
                account.lastReconciledDate.map { (account.id, $0) }
            }, uniquingKeysWith: { a, _ in a }),
            categories: Dictionary(categories.map {
                ($0.id, InsightCategoryInfo(name: $0.name, emoji: $0.emoji))
            }, uniquingKeysWith: { a, _ in a }),
            plugCategoryIDs: transactionStore.systemCategoryIDs(for: .reconciliationAdjustment),
            topLevelGroupOfAccount: topLevelGroupOfAccount,
            groupNames: Dictionary(groups.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a }),
            buckets: transactionStore.remarkBuckets.map {
                InsightBucketInfo(id: $0.id, name: $0.name, terms: RemarkMatcher.parse($0.terms))
            },
            current: currentDateInterval,
            periods: historyPeriods(count: historyCount, now: now),
            now: now,
            periodKind: periodKind,
            showsSaved: active.contains { $0.accountType == .goal },
            showsDebt: active.contains { $0.accountType == .debt },
            trendCount: trendPeriodCount
        )
    }

    /// Enough earlier periods for 12 in the pace band, 6–8 for What
    /// Changed, and 6 in the trend.
    private var historyCount: Int {
        switch timeRange {
        case .thisWeek:  return 16
        case .thisMonth: return 18
        case .thisYear:  return 8
        case .allTime:   return trendPeriodCount
        }
    }

    /// The last `count` periods ending at the one on screen, oldest first.
    /// "All Time" has no period size, so it uses calendar months.
    /// - Parameter labelsYear: month labels carry the year ("Mar 26"), for
    ///   windows that can span more than a year.
    func historyPeriods(count: Int, now: Date, labelsYear: Bool = false) -> [InsightPeriod] {
        let calendar = Calendar.current
        let formatter = DateFormatter()
        switch timeRange {
        case .thisWeek:            formatter.setLocalizedDateFormatFromTemplate("d MMM")
        case .thisMonth, .allTime: formatter.setLocalizedDateFormatFromTemplate(labelsYear ? "MMM yy" : "MMM")
        case .thisYear:            formatter.dateFormat = "yyyy"
        }

        var periods: [InsightPeriod] = []
        for back in stride(from: count - 1, through: 0, by: -1) {
            let periodInterval: DateInterval?
            if timeRange == .allTime {
                periodInterval = calendar.date(byAdding: .month, value: -back, to: now)
                    .flatMap { calendar.dateInterval(of: .month, for: $0) }
            } else {
                periodInterval = interval(offset: periodOffset - back)
            }
            guard let periodInterval else { continue }
            periods.append(InsightPeriod(interval: periodInterval,
                                         label: formatter.string(from: periodInterval.start),
                                         isInProgress: periodInterval.contains(now)))
        }
        return periods
    }
}
