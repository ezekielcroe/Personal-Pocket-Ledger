//
//  InsightsView+Trend.swift
//  Pocket Ledger
//
//  Insights: Pace (while the period is in progress) and Income and
//  Spending over recent periods.
//

import SwiftUI

extension InsightsView {

    // MARK: - Pace

    @ViewBuilder
    var paceCard: some View {
        if let pace = result.pace {
            VStack(alignment: .leading, spacing: 8) {
                Text("Pace")
                    .font(.headline)
                // One of the page's three generated sentences.
                Text("On course for \(projectionText(pace)) this \(viewModel.periodNoun).")
                    .font(.subheadline)
                PaceChart(pace: pace, ticks: paceTicks, currencySymbol: currencySymbol)
                    .frame(height: 180)
                ChartKey(items: [
                    ChartKeyItem(swatch: .fill(.flowSpent),
                                 text: "\(pace.spentSoFar.formattedCurrency(symbol: currencySymbol)) so far"),
                    ChartKeyItem(swatch: .dashed, text: "Typical by now \(typicalByNow(pace))"),
                ])
                Text("One-offs are left out. The shaded band is where your past \(pace.baselineCount) \(viewModel.periodNoun)s usually were at each point.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .insightCard()
        }
    }

    /// The typical curve's value at today's point in the period.
    func typicalByNow(_ pace: PaceResult) -> String {
        let point = pace.band.last { $0.share <= pace.shareNow } ?? pace.band.first
        return (point?.median ?? 0).money.formattedCurrency(symbol: currencySymbol)
    }

    func projectionText(_ pace: PaceResult) -> String {
        let low = pace.projectionLow.formattedCurrency(symbol: currencySymbol)
        let high = pace.projectionHigh.formattedCurrency(symbol: currencySymbol)
        return low == high ? low : "\(low)–\(high)"
    }

    /// Day numbers for a month, weekday names for a week, month names for a
    /// year, placed by share of the period elapsed.
    var paceTicks: [(share: Double, label: String)] {
        let interval = viewModel.currentDateInterval
        let calendar = Calendar.current
        guard interval.duration > 0 else { return [] }
        func share(_ date: Date) -> Double { date.timeIntervalSince(interval.start) / interval.duration }

        var ticks: [(Double, String)] = []
        switch viewModel.timeRange {
        case .thisWeek:
            for offset in 0..<7 {
                guard let day = calendar.date(byAdding: .day, value: offset, to: interval.start) else { continue }
                ticks.append((share(day), day.formatted(.dateTime.weekday(.abbreviated))))
            }
        case .thisMonth:
            for offset in stride(from: 0, to: 31, by: 7) {
                guard let day = calendar.date(byAdding: .day, value: offset, to: interval.start),
                      day < interval.end else { continue }
                ticks.append((share(day), day.formatted(.dateTime.day())))
            }
        case .thisYear:
            for offset in stride(from: 0, to: 12, by: 3) {
                guard let month = calendar.date(byAdding: .month, value: offset, to: interval.start) else { continue }
                ticks.append((share(month), month.formatted(.dateTime.month(.abbreviated))))
            }
        case .allTime:
            break
        }
        return ticks
    }

    // MARK: - Income and Spending

    var incomeSpendingPoints: [IncomeSpendingPoint] {
        result.trend.map {
            IncomeSpendingPoint(label: $0.label, start: $0.interval.start,
                                income: $0.flows.income.double, spent: $0.flows.spent.double,
                                isInProgress: $0.isInProgress)
        }
    }

    var trendCard: some View {
        let points = incomeSpendingPoints
        return VStack(alignment: .leading, spacing: 8) {
            Text("Income and Spending")
                .font(.headline)

            if points.allSatisfy({ $0.income == 0 && $0.spent == 0 }) {
                Text("Nothing recorded in the \(viewModel.periodNoun)s shown")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 160)
            } else {
                IncomeSpendingChart(points: points, currencySymbol: currencySymbol, selection: $trendSelection)
                    .frame(height: 170)
                ChartKey(items: [
                    ChartKeyItem(swatch: .fill(.flowIncome), text: "Income"),
                    ChartKeyItem(swatch: .fill(.flowSpent), text: "Spent"),
                ])
                trendSelectionRow(points.first { $0.start == trendSelection } ?? points.last!)
            }
        }
        .insightCard()
    }

    /// The tapped period's figures, or the period on screen's when nothing
    /// is tapped.
    func trendSelectionRow(_ point: IncomeSpendingPoint) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(point.label)\(point.isInProgress ? " so far" : "")")
                .font(.subheadline.weight(.semibold))
            Text("In \(point.income.money.formattedCurrency(symbol: currencySymbol)) · Out \(point.spent.money.formattedCurrency(symbol: currencySymbol)) · \(point.leftOver >= 0 ? "Left" : "Over") \(abs(point.leftOver).money.formattedCurrency(symbol: currencySymbol))")
                .font(.subheadline.monospacedDigit())
                .foregroundColor(.secondary)
            Text(trendSelection == nil ? "Tap a \(viewModel.periodNoun) to see its figures." : "Tap it again to clear.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}
