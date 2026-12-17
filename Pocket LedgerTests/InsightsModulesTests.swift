//
//  InsightsModulesTests.swift
//  Pocket LedgerTests
//
//  The modules behind the redesigned Insights page: robust statistics,
//  the period index, waterfall and rates, pace, What Changed, recurring
//  bills, Who/Place/Tag rows and item detail.
//

import XCTest
import SwiftUI
@testable import Pocket_Ledger

/// The app's Transaction, not SwiftUI's.
private typealias Transaction = Pocket_Ledger.Transaction

final class InsightsModulesTests: XCTestCase {

    private let dbs = UUID(), fund = UUID()
    private let salary = UUID(), food = UUID(), rent = UUID(), transfer = UUID()
    private let calendar = Calendar.current

    /// Calendar months, oldest first, ending with the month containing `end`.
    private func months(_ count: Int, endingIn end: Date) -> [InsightPeriod] {
        (0..<count).reversed().compactMap { back in
            calendar.date(byAdding: .month, value: -back, to: end)
                .flatMap { calendar.dateInterval(of: .month, for: $0) }
                .map { InsightPeriod(interval: $0, label: "\($0.start)", isInProgress: $0.contains(end)) }
        }
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: hour))!
    }

    private func spend(_ amount: Decimal, on date: Date, category: UUID? = nil, who: [String] = [],
                       remark: String = "", oneOff: Bool = false) -> Transaction {
        Transaction(type: .outflow, accountID: dbs, categoryID: category ?? food, amount: amount, date: date,
                    isOutlier: oneOff, remark: remark, who: who)
    }

    private func input(_ transactions: [Transaction], periods: [InsightPeriod], now: Date,
                       kind: InsightPeriodKind = .month) -> InsightsInput {
        InsightsInput(
            transactions: transactions, filters: InsightFilters(), breakdownMode: .category, showsSpending: true,
            accountTypes: [dbs: .debit, fund: .goal], accountNames: [dbs: "DBS", fund: "Fund"],
            activeAccountIDs: [dbs, fund], lastReconciled: [dbs: now, fund: now],
            categories: [food: .init(name: "Food", emoji: "🍜"), rent: .init(name: "Rent", emoji: "🏠"),
                         salary: .init(name: "Salary", emoji: "💰")],
            plugCategoryIDs: [], topLevelGroupOfAccount: [:], groupNames: [:], buckets: [],
            current: periods.last!.interval, periods: periods, now: now, periodKind: kind,
            showsSaved: true, showsDebt: false)
    }

    // MARK: Robust statistics

    func testMedianPercentileAndMAD() {
        XCTAssertEqual(RobustStats.median([3, 1, 2]), 2)
        XCTAssertEqual(RobustStats.median([1, 2, 3, 4]), 2.5)
        XCTAssertEqual(RobustStats.percentile([10, 20, 30, 40, 50], 0.25), 20)
        XCTAssertEqual(RobustStats.percentile([0, 10], 0.25), 2.5)
        XCTAssertEqual(RobustStats.mad([1, 1, 2, 2, 4, 6, 9]), 1)
        XCTAssertNil(RobustStats.typical([1, 2]))
    }

    func testRobustZIsFlooredForASteadyBaseline() throws {
        // A $15 subscription every month: MAD is zero, so the scale falls
        // back to max(10% of 15, 5) = 5 rather than dividing by zero.
        let z = try XCTUnwrap(RobustStats.robustZ(30, baseline: [15, 15, 15, 15], minimumScale: 5))
        XCTAssertEqual(z, 3, accuracy: 0.0001)
    }

    func testTheilSenFindsASteadyRiseAndIgnoresOneSpike() throws {
        let fit = try XCTUnwrap(RobustStats.theilSen([100, 110, 120, 500, 140, 150]))
        XCTAssertEqual(fit.slope, 10, accuracy: 0.0001)
        XCTAssertGreaterThan(fit.agreement, 0.7)
    }

    // MARK: Period index

    func testBinarySearchFindsTheRightPeriod() {
        let starts = [date(2026, 1, 1, hour: 0), date(2026, 2, 1, hour: 0), date(2026, 3, 1, hour: 0)]
        XCTAssertNil(PeriodIndex.periodIndex(of: date(2025, 12, 31), starts: starts))
        XCTAssertEqual(PeriodIndex.periodIndex(of: date(2026, 1, 1, hour: 0), starts: starts), 0)
        XCTAssertEqual(PeriodIndex.periodIndex(of: date(2026, 2, 15), starts: starts), 1)
        XCTAssertEqual(PeriodIndex.periodIndex(of: date(2026, 9, 1), starts: starts), 2)
    }

    func testIndexTotalsEachPeriodAndMarksHistory() {
        let now = date(2026, 3, 20)
        let periods = months(4, endingIn: now)          // Dec, Jan, Feb, Mar
        let txs = [spend(10, on: date(2026, 1, 5)), spend(20, on: date(2026, 2, 5)),
                   spend(5, on: date(2026, 3, 2)), spend(7, on: date(2026, 3, 3), oneOff: true)]
        let index = PeriodIndex(transactions: txs, periods: periods, classifier: FlowClassifier(input(txs, periods: periods, now: now)))
        XCTAssertEqual(index.buckets.map(\.flows.spent), [0, 10, 20, 12])
        XCTAssertEqual(index.buckets.map(\.hasHistory), [false, true, true, true])
        XCTAssertEqual(index.baseline(limit: 6).count, 2, "December predates the first transaction")
    }

    // MARK: Waterfall and rates

    func testWaterfallStepsAndLeftOver() {
        var flows = PillarFlows()
        flows.income = 5000; flows.spentTypical = 3000; flows.savedIn = 1000; flows.savedOut = 200
        let columns = WaterfallBuilder.columns(flows, showsSaved: true, showsDebt: false)
        XCTAssertEqual(columns.map(\.kind), [.income, .fromGoals, .spent, .saved, .leftOver],
                       "Money from Goals stacks on income before anything goes out")
        XCTAssertEqual(columns.last?.end, 1200)
        XCTAssertEqual(columns[1].start, 5000)
        XCTAssertEqual(columns[1].end, 5200)
        XCTAssertTrue(columns[1].stepsUp)
        XCTAssertEqual(columns[2].start, 5200, "Spent starts from income plus what came out of Goals")
        XCTAssertFalse(columns[2].stepsUp)
        XCTAssertEqual(columns.map(\.isFloating), [false, true, true, true, false])

        flows.spentTypical = 6000
        XCTAssertTrue(WaterfallBuilder.columns(flows, showsSaved: true, showsDebt: false).last!.isOverspent)
    }

    func testRatesNeedIncomeAndCarryTheUsualRate() {
        var flows = PillarFlows()
        XCTAssertTrue(RatesBuilder.rows(flows, baseline: [], showsSaved: true, showsDebt: false).isEmpty)
        flows.income = 1000; flows.spentTypical = 600; flows.savedIn = 200
        var past = PillarFlows(); past.income = 1000; past.spentTypical = 500; past.savedIn = 100
        let rows = RatesBuilder.rows(flows, baseline: [past, past, past], showsSaved: true, showsDebt: false)
        XCTAssertEqual(rows.map(\.kind), [.spent, .saved, .leftOver])
        XCTAssertEqual(rows[0].rate, 0.6, accuracy: 0.0001)
        XCTAssertEqual(rows[1].typical ?? 0, 0.1, accuracy: 0.0001)
    }

    // MARK: Pace

    func testPaceProjectsFromPastRemainders() throws {
        let now = date(2026, 4, 16)
        let periods = months(4, endingIn: now)          // Jan, Feb, Mar, Apr (in progress)
        var txs: [Transaction] = []
        for m in 1...3 {
            txs.append(spend(100, on: date(2026, m, 5)))
            txs.append(spend(300, on: date(2026, m, 25)))
        }
        txs.append(spend(150, on: date(2026, 4, 5)))
        txs.append(spend(999, on: date(2026, 4, 6), oneOff: true))
        let index = PeriodIndex(transactions: txs, periods: periods, classifier: FlowClassifier(input(txs, periods: periods, now: now)))
        let bucket = try XCTUnwrap(index.current)
        let share = now.timeIntervalSince(bucket.interval.start) / bucket.interval.duration
        let pace = try XCTUnwrap(PaceModel.compute(current: bucket, baseline: index.baseline(limit: 12),
                                                   shareNow: share, samples: 30))
        XCTAssertEqual(pace.spentSoFar, 150, "One-offs are left out")
        XCTAssertEqual(pace.projectionLow, 450)
        XCTAssertEqual(pace.projectionHigh, 450)
        XCTAssertEqual(pace.band.last?.median, 400)
    }

    func testPaceNeedsThreePastPeriods() {
        let now = date(2026, 4, 16)
        let periods = months(3, endingIn: now)
        let txs = [spend(10, on: date(2026, 2, 5)), spend(10, on: date(2026, 3, 5))]
        let index = PeriodIndex(transactions: txs, periods: periods, classifier: FlowClassifier(input(txs, periods: periods, now: now)))
        XCTAssertNil(PaceModel.compute(current: index.current!, baseline: index.baseline(limit: 12),
                                       shareNow: 0.5, samples: 30))
    }

    // MARK: What Changed

    func testASpikeIsFlaggedAndSteadySpendingIsNot() throws {
        let now = date(2026, 8, 31, hour: 23)
        let periods = months(7, endingIn: date(2026, 8, 15))   // Feb–Aug; Aug complete as of now
        var txs: [Transaction] = []
        for m in 2...7 {
            txs.append(spend(1000, on: date(2026, m, 1), category: rent))
            for d in [3, 10, 17] { txs.append(spend(20, on: date(2026, m, d), who: ["Kopitiam"])) }
        }
        txs.append(spend(1000, on: date(2026, 8, 1), category: rent))
        for d in [3, 5, 8, 10, 12, 15, 17, 20, 22] { txs.append(spend(20, on: date(2026, 8, d), who: ["Kopitiam"])) }

        let base = input(txs, periods: periods.map {
            InsightPeriod(interval: $0.interval, label: $0.label, isInProgress: false)
        }, now: now)
        let index = PeriodIndex(transactions: txs, periods: base.periods, classifier: FlowClassifier(base))
        let context = MoversRanker.Context(categories: base.categories,
                                           entities: EntityIndex(transactions: txs),
                                           shareNow: nil, baselineLimit: 6)
        let result = try XCTUnwrap(MoversRanker.rank(index: index, context: context))
        let names = result.rows.map(\.name)
        XCTAssertTrue(names.contains("Food"))
        XCTAssertTrue(names.contains("Kopitiam"))
        XCTAssertFalse(names.contains("Rent"), "Steady rent is not a mover")

        let food = try XCTUnwrap(result.rows.first { $0.name == "Food" })
        XCTAssertEqual(food.count, 9)
        XCTAssertEqual(food.typicalCount, 3)
        XCTAssertEqual(MoversRanker.driver(for: food), .moreVisits)
    }

    private func mover(count: Int?, typicalCount: Double?, average: Double?, typicalAverage: Double?,
                       isNew: Bool = false) -> MoverRow {
        MoverRow(item: .category(food), name: "Food", emoji: "", current: 100, baseline: [50, 50, 50],
                 typical: RobustStats.typical([50, 50, 50])!, z: isNew ? nil : 3,
                 count: count, typicalCount: typicalCount, average: average, typicalAverage: typicalAverage)
    }

    func testDriverNamesWhicheverMovedMore() {
        // Same visits, ticket doubled.
        XCTAssertEqual(MoversRanker.driver(for: mover(count: 5, typicalCount: 5, average: 20, typicalAverage: 10)),
                       .biggerPurchases)
        // Half the visits, slightly bigger ticket.
        XCTAssertEqual(MoversRanker.driver(for: mover(count: 2, typicalCount: 4, average: 12, typicalAverage: 10)),
                       .fewerVisits)
        XCTAssertEqual(MoversRanker.driver(for: mover(count: 6, typicalCount: 6, average: 5, typicalAverage: 10)),
                       .smallerPurchases)
        // No visit figures, or a new item: nothing to say.
        XCTAssertNil(MoversRanker.driver(for: mover(count: nil, typicalCount: nil, average: nil, typicalAverage: nil)))
        XCTAssertNil(MoversRanker.driver(for: mover(count: 5, typicalCount: 2, average: 20, typicalAverage: 10, isNew: true)))
    }

    // MARK: Card visibility

    func testHiddenCardsRoundTripAndIgnoreUnknownNames() {
        let stored = InsightCard.store([.bills, .pace])
        XCTAssertEqual(stored, "pace,bills", "Stored in page order")
        XCTAssertEqual(InsightCard.hidden(from: stored), [.pace, .bills])
        XCTAssertEqual(InsightCard.hidden(from: "pace,someFutureCard,,calendar"), [.pace, .calendar])
        XCTAssertEqual(InsightCard.hidden(from: ""), [])
    }

    func testMoversNeedThreePeriodsWithData() {
        let now = date(2026, 3, 31, hour: 23)
        let periods = months(3, endingIn: date(2026, 3, 15))
        let txs = [spend(10, on: date(2026, 2, 5)), spend(90, on: date(2026, 3, 5))]
        let base = input(txs, periods: periods, now: now)
        let index = PeriodIndex(transactions: txs, periods: periods, classifier: FlowClassifier(base))
        let context = MoversRanker.Context(categories: base.categories, entities: EntityIndex(transactions: txs),
                                           shareNow: nil, baselineLimit: 6)
        XCTAssertNil(MoversRanker.rank(index: index, context: context))
    }

    // MARK: Recurring

    func testMonthlySubscriptionIsFoundAndIrregularSpendingIsNot() throws {
        var txs: [Transaction] = []
        for m in 1...6 { txs.append(spend(15.98, on: date(2026, m, 3), who: ["Netflix"])) }
        for (m, d) in [(1, 2), (1, 20), (3, 9), (5, 30)] { txs.append(spend(40, on: date(2026, m, d), who: ["Uniqlo"])) }
        // An older remark counts as a payee too.
        for m in 1...4 { txs.append(spend(9.99, on: date(2026, m, 10), remark: "Spotify")) }

        let bills = RecurringDetector.detect(txs, now: date(2026, 6, 20))
        XCTAssertEqual(Set(bills.map(\.payee)), ["Netflix", "Spotify"])
        let netflix = try XCTUnwrap(bills.first { $0.payee == "Netflix" })
        XCTAssertEqual(netflix.cadence, .monthly)
        XCTAssertFalse(netflix.isOverdue)
        XCTAssertTrue(try XCTUnwrap(bills.first { $0.payee == "Spotify" }).isOverdue,
                      "Not seen since April, more than half a cycle past due")
        XCTAssertEqual(RecurringDetector.monthlyTotal(bills), 15.98)
    }

    // MARK: Who, Place and Tag rows

    func testOneOffDescriptionsStayOutOfTagRows() {
        let txs = [
            spend(10, on: date(2026, 1, 2), remark: "Dinner with Sam at Lau Pa Sat"),
            spend(5, on: date(2026, 1, 3), remark: "coffee"),
            spend(6, on: date(2026, 1, 4), remark: "Coffee"),
            Transaction(type: .outflow, accountID: dbs, categoryID: food, amount: 30, date: date(2026, 1, 5),
                        tags: ["date night"]),
        ]
        let index = EntityIndex(transactions: txs)
        let rows = index.breakdown(txs, field: .tag)
        XCTAssertEqual(Set(rows.items.map(\.name)), ["Coffee", "date night"])
        XCTAssertEqual(rows.rest?.amount, 10)
        XCTAssertFalse(index.hasData(for: .place))
    }

    // MARK: Item detail

    func testItemDetailReportsDriftAndLastYear() throws {
        let now = date(2027, 2, 10)
        let periods = months(20, endingIn: now)
        var txs: [Transaction] = []
        for (offset, period) in periods.enumerated() {
            txs.append(spend(Decimal(100 + offset * 10), on: period.interval.start.addingTimeInterval(86_400 * 2)))
        }
        let base = input(txs, periods: periods, now: now)
        let detail = ItemDetailBuilder.build(.category(food), input: base, periods: periods, window: 8,
                                             showsLastYear: true)
        XCTAssertEqual(detail.points.count, 8)
        XCTAssertEqual(try XCTUnwrap(detail.drift), 10, accuracy: 0.0001)
        let last = try XCTUnwrap(detail.points.last)
        XCTAssertEqual(try XCTUnwrap(last.lastYear), last.amount - 120, accuracy: 0.0001)
        XCTAssertEqual(detail.transactions.count, 1)
    }

    // MARK: Colour

    func testHeatmapRampGetsSteadilyStrongerInBothModes() {
        func lightness(_ color: Color, _ style: UIUserInterfaceStyle) -> Double {
            let resolved = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            resolved.getRed(&r, green: &g, blue: &b, alpha: &a)
            func lin(_ c: CGFloat) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
            let l = 0.4122214708 * lin(r) + 0.5363325363 * lin(g) + 0.0514459929 * lin(b)
            let m = 0.2119034982 * lin(r) + 0.6806995451 * lin(g) + 0.1073969566 * lin(b)
            let s = 0.0883024619 * lin(r) + 0.2817188376 * lin(g) + 0.6299787005 * lin(b)
            return 0.2104542553 * cbrt(l) + 0.7936178080 * cbrt(m) - 0.0040720468 * cbrt(s)
        }
        let light = Color.heatmapRamp.map { lightness($0, .light) }
        let dark = Color.heatmapRamp.map { lightness($0, .dark) }
        XCTAssertEqual(light, light.sorted(by: >), "Light mode darkens step by step")
        XCTAssertEqual(dark, dark.sorted(), "Dark mode brightens step by step")
    }
}
