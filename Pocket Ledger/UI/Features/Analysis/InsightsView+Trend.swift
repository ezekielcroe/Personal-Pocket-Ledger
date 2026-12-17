//
//  InsightsView+Trend.swift
//  Pocket Ledger
//
//  Insights: Pace (while the period is in progress) and the Trend.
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
                Text("Spending so far, one-offs left out. The shaded band is where your past \(pace.baselineCount) \(viewModel.periodNoun)s usually were by this point.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .insightCard()
        }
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

    // MARK: - Trend

    /// Flows the trend can draw.
    var trendFlows: [WaterfallKind] { [.spent, .income, .saved, .debtPaid, .leftOver] }

    var trendBars: [TrendBar] {
        result.trend.map { period in
            TrendBar(label: period.label, start: period.interval.start,
                     value: ItemDetailBuilder.value(of: viewModel.trendFlow, in: period.flows),
                     isInProgress: period.isInProgress)
        }
    }

    var trendCard: some View {
        let bars = trendBars
        let flow = viewModel.trendFlow
        let typical = result.trendTypical[flow]
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Trend")
                    .font(.headline)
                Spacer()
                // Changes what this card draws, nothing else.
                Picker("Flow", selection: $viewModel.trendFlow) {
                    ForEach(trendFlows, id: \.self) { kind in
                        Text(kind.title).tag(kind)
                    }
                }
                .pickerStyle(.menu)
            }

            if bars.allSatisfy({ $0.value == 0 }) {
                Text("No \(flow.title.lowercased()) in the \(viewModel.periodNoun)s shown")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 160)
            } else {
                TrendColumnsChart(bars: bars, typical: typical, tint: flow.tint,
                                  currencySymbol: currencySymbol, title: "\(flow.title) by \(viewModel.periodNoun)",
                                  selection: $trendSelection,
                                  onOpen: viewModel.supportsNavigation ? { bar in
                                      viewModel.show(periodStarting: bar.start)
                                  } : nil)
                    .frame(height: 170)

                if let selected = bars.first(where: { $0.start == trendSelection }) {
                    trendSelectionRow(selected)
                }
            }

            Text(trendCaption(typical: typical))
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .insightCard()
    }

    /// The selected column's figure, and the way to that period.
    func trendSelectionRow(_ bar: TrendBar) -> some View {
        HStack {
            Text("\(bar.label)\(bar.isInProgress ? " so far" : ""): \(bar.value.money.formattedCurrency(symbol: currencySymbol))")
                .font(.subheadline.monospacedDigit())
            Spacer()
            if viewModel.supportsNavigation, bar.start != viewModel.currentDateInterval.start {
                Button {
                    viewModel.show(periodStarting: bar.start)
                } label: {
                    HStack(spacing: 4) {
                        Text("Show \(bar.label)")
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                    }
                    .font(.subheadline)
                }
                .frame(minHeight: 44)
            }
        }
    }

    func trendCaption(typical: RobustStats.Typical?) -> String {
        var parts: [String] = []
        if typical != nil {
            parts.append("The band is your usual range in earlier \(viewModel.periodNoun)s, one-offs left out.")
        }
        if result.trend.last?.isInProgress == true {
            parts.append("The lighter column is still in progress.")
        }
        if viewModel.supportsNavigation {
            parts.append("Tap a column for its figure; tap again to go to that \(viewModel.periodNoun).")
        }
        return parts.joined(separator: " ")
    }
}
