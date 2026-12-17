//
//  InsightCharts.swift
//  Pocket Ledger
//
//  The charts on the Insights page and item detail. Shared rules:
//  - Bars at most 24pt thick with 4pt rounded ends; lines 2pt; dots 8pt
//    with a 2pt ring in the card's surface colour.
//  - Typical bands are a 10% wash of the series hue; reference lines are
//    1.5pt dashed in the secondary colour and end in a name and a number.
//  - Gridlines are solid hairlines. Labels are selective: an endpoint, an
//    extreme, or the one item a card is about.
//  - Text never wears a series colour, nothing is smaller than .caption,
//    and every amount uses monospaced digits.
//  - Each chart has an AXChartDescriptor for Audio Graphs.
//

import SwiftUI
import Charts

// MARK: - Shared

enum ChartMetrics {
    static let maxBarWidth: CGFloat = 24
    static let barCorner: CGFloat = 4
    static let lineWidth: CGFloat = 2
    static let referenceStroke = StrokeStyle(lineWidth: 1.5, dash: [4, 3])
    /// 8pt dot = 64 square points; its ring is 2pt wider all round.
    static let dotSize: CGFloat = 64
    static let ringSize: CGFloat = 144
    static let bandOpacity = 0.1

    /// Bars stay at most 24pt but thin out when many share the width.
    static func barWidth(count: Int) -> MarkDimension {
        count <= 8 ? .fixed(maxBarWidth) : count <= 13 ? .fixed(14) : .fixed(9)
    }
}

/// "$1.2K"-style axis labels.
func compactMoney(_ value: Double, symbol: String) -> String {
    let sign = value < 0 ? "−" : ""
    return sign + symbol + abs(value).formatted(.number.notation(.compactName).precision(.significantDigits(2)))
}

/// The colour of each flow's marks.
extension WaterfallKind {
    var tint: Color {
        switch self {
        case .income, .leftOver:   return .flowIncome
        case .spent:               return .flowSpent
        case .saved, .fromGoals:   return .flowSaved
        case .debtPaid:            return .flowDebtPaid
        }
    }
}

/// A one-series descriptor for Audio Graphs.
struct SeriesChartDescriptor: AXChartDescriptorRepresentable {
    let title: String
    let labels: [String]
    let values: [Double]
    let currencySymbol: String

    func makeChartDescriptor() -> AXChartDescriptor {
        let low = min(values.min() ?? 0, 0), high = max(values.max() ?? 0, low + 1)
        let symbol = currencySymbol
        let x = AXCategoricalDataAxisDescriptor(title: "Period", categoryOrder: labels)
        let y = AXNumericDataAxisDescriptor(title: "Amount", range: low...high, gridlinePositions: []) {
            symbol + $0.formatted(.number.precision(.fractionLength(0)))
        }
        let series = AXDataSeriesDescriptor(name: title, isContinuous: false,
                                            dataPoints: zip(labels, values).map { AXDataPoint(x: $0, y: $1) })
        return AXChartDescriptor(title: title, summary: nil, xAxis: x, yAxis: y, additionalAxes: [], series: [series])
    }
}

// MARK: - Waterfall

/// Where It Went: income from zero, each flow as a floating step, and Left
/// Over from zero. Tapping a column opens what's behind it.
struct WaterfallChart: View {
    let columns: [WaterfallColumn]
    let currencySymbol: String
    let onSelect: (WaterfallKind) -> Void
    @State private var selection: String?

    var body: some View {
        Chart {
            ForEach(columns) { column in
                BarMark(x: .value("Flow", column.kind.title),
                        yStart: .value("From", column.start.double),
                        yEnd: .value("To", column.end.double),
                        width: .fixed(ChartMetrics.maxBarWidth))
                    .foregroundStyle(column.isOverspent ? Color.problem : column.kind.tint)
                    .cornerRadius(ChartMetrics.barCorner)
                    .annotation(position: column.end >= column.start ? .top : .bottom, spacing: 4) {
                        Text(column.amount.formattedCurrency(symbol: currencySymbol))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.primary)
                            .fixedSize()
                    }
                    .accessibilityLabel(column.isOverspent ? "Overspent" : column.kind.title)
                    .accessibilityValue(column.amount.formattedCurrency(symbol: currencySymbol))
            }
            // A solid zero line, so Left Over below it reads as overspent.
            RuleMark(y: .value("Zero", 0))
                .lineStyle(StrokeStyle(lineWidth: 1))
                .foregroundStyle(Color.primary.opacity(0.4))
        }
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks { value in
                AxisValueLabel(collisionResolution: .greedy) {
                    if let title = value.as(String.self) {
                        if title == WaterfallKind.leftOver.title, columns.last?.isOverspent == true {
                            Label("Overspent", systemImage: "exclamationmark.triangle.fill")
                                .labelStyle(.titleAndIcon)
                                .foregroundStyle(Color.problem)
                        } else {
                            Text(title)
                        }
                    }
                }
                .font(.caption)
            }
        }
        .chartYScale(domain: yDomain)
        .chartXSelection(value: $selection)
        .onChange(of: selection) { _, title in
            guard let title, let kind = WaterfallKind.allCases.first(where: { $0.title == title }) else { return }
            selection = nil
            onSelect(kind)
        }
        .accessibilityChartDescriptor(SeriesChartDescriptor(
            title: "Where it went", labels: columns.map(\.kind.title),
            values: columns.map { ($0.end - $0.start).double }, currencySymbol: currencySymbol))
        .accessibilityActions {
            ForEach(columns) { column in
                Button("Show \(column.kind.title)") { onSelect(column.kind) }
            }
        }
    }

    /// Room above the tallest column and below zero for the end labels.
    private var yDomain: ClosedRange<Double> {
        let ends = columns.flatMap { [$0.start.double, $0.end.double] }
        let high = max(ends.max() ?? 0, 1), low = min(ends.min() ?? 0, 0)
        let pad = (high - low) * 0.16
        return (low < 0 ? low - pad : 0)...(high + pad)
    }
}

// MARK: - Rates

/// One ratio against its own whole: name, a thin meter, the percentage and
/// a tick at the usual rate in earlier periods.
struct RateMeterRow: View {
    let row: RateRow

    var body: some View {
        HStack(spacing: 12) {
            Text(row.kind.title)
                .font(.subheadline)
                .frame(minWidth: 84, alignment: .leading)
            GeometryReader { geo in
                let width = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.chartEmptyCell)
                    Capsule()
                        .fill(row.rate < 0 ? Color.problem : row.kind.tint)
                        .frame(width: width * clamp(abs(row.rate)))
                    if let typical = row.typical {
                        Rectangle()
                            .fill(Color.primary)
                            .frame(width: 2, height: 12)
                            .offset(x: width * clamp(typical) - 1)
                    }
                }
                .frame(height: 6)
                .frame(maxHeight: .infinity)
            }
            .frame(height: 12)
            .accessibilityHidden(true)
            Text(percent(row.rate))
                .font(.subheadline.monospacedDigit())
                .frame(minWidth: 48, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.kind.title)
        .accessibilityValue(percent(row.rate) + (row.typical.map { ", usually \(percent($0))" } ?? ""))
    }

    private func clamp(_ value: Double) -> CGFloat { CGFloat(min(max(value, 0), 1)) }

    private func percent(_ value: Double) -> String {
        (value < 0 ? "−" : "") + "\(Int((abs(value) * 100).rounded()))%"
    }
}

// MARK: - Pace

/// Cumulative spending so far against the typical band of past periods.
struct PaceChart: View {
    let pace: PaceResult
    /// (share, label) pairs for the x-axis: days, weekdays or months.
    let ticks: [(share: Double, label: String)]
    let currencySymbol: String

    var body: some View {
        let typicalEnd = pace.band.last
        Chart {
            ForEach(pace.band) { point in
                AreaMark(x: .value("Elapsed", point.share),
                         yStart: .value("Low", point.lower),
                         yEnd: .value("High", point.upper))
                    .foregroundStyle(Color.flowSpent.opacity(ChartMetrics.bandOpacity))
                    .accessibilityHidden(true)
                LineMark(x: .value("Elapsed", point.share), y: .value("Typical", point.median),
                         series: .value("Series", "Typical"))
                    .foregroundStyle(Color.chartReference)
                    .lineStyle(ChartMetrics.referenceStroke)
                    .accessibilityHidden(true)
            }
            if let typicalEnd {
                PointMark(x: .value("Elapsed", typicalEnd.share), y: .value("Typical", typicalEnd.median))
                    .symbolSize(0)
                    .annotation(position: .leading, spacing: 4) {
                        Text("Typical \(typicalEnd.median.money.formattedCurrency(symbol: currencySymbol))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .fixedSize()
                    }
                    .accessibilityHidden(true)
            }
            ForEach(pace.line) { point in
                LineMark(x: .value("Elapsed", point.share), y: .value("Spent", point.amount),
                         series: .value("Series", "This period"))
                    .foregroundStyle(Color.flowSpent)
                    .lineStyle(StrokeStyle(lineWidth: ChartMetrics.lineWidth))
                    .interpolationMethod(.stepEnd)
            }
            if let last = pace.line.last {
                PointMark(x: .value("Elapsed", last.share), y: .value("Spent", last.amount))
                    .symbolSize(ChartMetrics.ringSize)
                    .foregroundStyle(Color(.secondarySystemGroupedBackground))
                PointMark(x: .value("Elapsed", last.share), y: .value("Spent", last.amount))
                    .symbolSize(ChartMetrics.dotSize)
                    .foregroundStyle(Color.flowSpent)
                    .annotation(position: last.share > 0.6 ? .topLeading : .topTrailing, spacing: 4) {
                        Text("\(pace.spentSoFar.formattedCurrency(symbol: currencySymbol)) so far")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.primary)
                            .fixedSize()
                    }
                    .accessibilityLabel("Spent so far")
                    .accessibilityValue(pace.spentSoFar.formattedCurrency(symbol: currencySymbol))
            }
        }
        .chartXScale(domain: 0...1)
        .chartXAxis {
            AxisMarks(values: ticks.map(\.share)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(Color.chartGrid)
                AxisValueLabel {
                    if let share = value.as(Double.self),
                       let tick = ticks.first(where: { abs($0.share - share) < 0.0001 }) {
                        Text(tick.label)
                    }
                }
                .font(.caption)
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(Color.chartGrid)
                AxisValueLabel {
                    if let amount = value.as(Double.self) { Text(compactMoney(amount, symbol: currencySymbol)) }
                }
                .font(.caption)
            }
        }
        .accessibilityChartDescriptor(SeriesChartDescriptor(
            title: "Spending so far",
            labels: pace.line.map { "\(Int(($0.share * 100).rounded()))% through" },
            values: pace.line.map(\.amount), currencySymbol: currencySymbol))
    }
}

// MARK: - Trend Columns

/// One column of a trend chart.
struct TrendBar: Identifiable {
    let label: String
    let start: Date
    let value: Double
    let isInProgress: Bool
    var lastYear: Double? = nil
    var id: Date { start }
}

/// Columns per period with a typical band and dashed typical line behind
/// them. Bars outside the band get an end label; the rest are read from the
/// axis or by tapping. Tapping a column selects it; tapping it again calls
/// `onOpen`.
struct TrendColumnsChart: View {
    let bars: [TrendBar]
    let typical: RobustStats.Typical?
    let tint: Color
    let currencySymbol: String
    var title: String = "Trend"
    @Binding var selection: Date?
    var onOpen: ((TrendBar) -> Void)? = nil

    var body: some View {
        Chart {
            if let typical {
                RectangleMark(yStart: .value("Low", typical.lower), yEnd: .value("High", typical.upper))
                    .foregroundStyle(tint.opacity(ChartMetrics.bandOpacity))
                    .accessibilityHidden(true)
                RuleMark(y: .value("Typical", typical.median))
                    .foregroundStyle(Color.chartReference)
                    .lineStyle(ChartMetrics.referenceStroke)
                    .annotation(position: .top, alignment: .leading, spacing: 2) {
                        Text("Typical \(typical.median.money.formattedCurrency(symbol: currencySymbol))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("Typical")
                    .accessibilityValue(typical.median.money.formattedCurrency(symbol: currencySymbol))
            }
            ForEach(bars) { bar in
                BarMark(x: .value("Period", bar.label), y: .value("Amount", bar.value),
                        width: ChartMetrics.barWidth(count: bars.count))
                    .foregroundStyle(color(for: bar))
                    .cornerRadius(ChartMetrics.barCorner)
                    .annotation(position: bar.value >= 0 ? .top : .bottom, spacing: 2) {
                        if showsLabel(bar) {
                            Text(compactMoney(bar.value, symbol: currencySymbol))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.primary)
                                .fixedSize()
                        }
                    }
                    .accessibilityLabel(bar.isInProgress ? "\(bar.label), so far" : bar.label)
                    .accessibilityValue(bar.value.money.formattedCurrency(symbol: currencySymbol))
                if let lastYear = bar.lastYear {
                    PointMark(x: .value("Period", bar.label), y: .value("Last year", lastYear))
                        .symbol(Circle().strokeBorder(lineWidth: 2))
                        .symbolSize(ChartMetrics.dotSize)
                        .foregroundStyle(Color.primary)
                        .accessibilityLabel("\(bar.label) last year")
                        .accessibilityValue(lastYear.money.formattedCurrency(symbol: currencySymbol))
                }
            }
            RuleMark(y: .value("Zero", 0))
                .lineStyle(StrokeStyle(lineWidth: 0.5))
                .foregroundStyle(Color.chartGrid)
        }
        .chartXAxis {
            AxisMarks { _ in
                AxisValueLabel(collisionResolution: .greedy).font(.caption)
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(Color.chartGrid)
                AxisValueLabel {
                    if let amount = value.as(Double.self) { Text(compactMoney(amount, symbol: currencySymbol)) }
                }
                .font(.caption)
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .onTapGesture { location in
                        guard let plot = proxy.plotFrame else { return }
                        let x = location.x - geo[plot].origin.x
                        guard let label: String = proxy.value(atX: x),
                              let bar = bars.first(where: { $0.label == label }) else {
                            selection = nil
                            return
                        }
                        if selection == bar.start, let onOpen {
                            onOpen(bar)
                        } else {
                            selection = bar.start
                        }
                        Haptics.selectionChanged()
                    }
            }
        }
        .accessibilityChartDescriptor(SeriesChartDescriptor(
            title: title, labels: bars.map(\.label), values: bars.map(\.value), currencySymbol: currencySymbol))
    }

    private func color(for bar: TrendBar) -> Color {
        if let selection, selection != bar.start { return tint.opacity(0.35) }
        return bar.isInProgress ? tint.opacity(0.55) : tint
    }

    /// Direct labels only where a bar leaves the typical range (or for
    /// every bar while there's no range yet, if there are few).
    private func showsLabel(_ bar: TrendBar) -> Bool {
        guard let typical else { return bars.count <= 6 && bar.value != 0 }
        return bar.value < typical.lower || bar.value > typical.upper
    }
}

// MARK: - Strip Chart

/// Past periods as grey dots on a grey 25th–75th band, and this period as
/// one dot in the flow's colour.
struct MoverStripChart: View {
    let baseline: [Double]
    let typical: RobustStats.Typical
    let current: Double
    let tint: Color

    var body: some View {
        let high = max((baseline + [current, typical.upper]).max() ?? 1, 1) * 1.05
        Chart {
            RectangleMark(xStart: .value("Low", typical.lower), xEnd: .value("High", typical.upper),
                          yStart: .value("Band", 0.25), yEnd: .value("Band", 0.75))
                .foregroundStyle(Color.chartReference.opacity(0.15))
            ForEach(Array(baseline.enumerated()), id: \.offset) { _, value in
                PointMark(x: .value("Past", value), y: .value("Row", 0.5))
                    .symbolSize(36)
                    .foregroundStyle(Color.chartReference.opacity(0.6))
            }
            PointMark(x: .value("Now", current), y: .value("Row", 0.5))
                .symbolSize(ChartMetrics.ringSize)
                .foregroundStyle(Color(.secondarySystemGroupedBackground))
            PointMark(x: .value("Now", current), y: .value("Row", 0.5))
                .symbolSize(ChartMetrics.dotSize)
                .foregroundStyle(tint)
        }
        .chartXScale(domain: 0...high)
        .chartYScale(domain: 0...1)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .accessibilityHidden(true)
    }
}

// MARK: - Small Columns

/// A small column chart with a dashed median line, for visits and average
/// ticket per period in item detail.
struct SmallColumnChart: View {
    let title: String
    let labels: [String]
    let values: [Double?]
    let median: Double?
    let format: (Double) -> String

    var body: some View {
        Chart {
            ForEach(Array(zip(labels, values).enumerated()), id: \.offset) { _, pair in
                if let value = pair.1 {
                    BarMark(x: .value("Period", pair.0), y: .value(title, value),
                            width: ChartMetrics.barWidth(count: labels.count))
                        .foregroundStyle(Color.chartReference.opacity(0.6))
                        .cornerRadius(ChartMetrics.barCorner)
                        .accessibilityLabel(pair.0)
                        .accessibilityValue(format(value))
                }
            }
            if let median {
                RuleMark(y: .value("Median", median))
                    .foregroundStyle(Color.chartReference)
                    .lineStyle(ChartMetrics.referenceStroke)
                    .annotation(position: .top, alignment: .leading, spacing: 2) {
                        Text("Typical \(format(median))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 2)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(Color.chartGrid)
                AxisValueLabel {
                    if let v = value.as(Double.self) { Text(format(v)) }
                }
                .font(.caption)
            }
        }
    }
}

// MARK: - Heatmap

/// Each day of the period as one cell, coloured on the Spent ramp. Weeks
/// run left to right, weekdays down the side.
struct SpendingHeatmap: View {
    let interval: DateInterval
    let daily: [Date: Decimal]
    let currencySymbol: String
    let onSelect: (Date) -> Void

    private var calendar: Calendar { .current }

    private var days: [Date] {
        var result: [Date] = []
        var day = calendar.startOfDay(for: interval.start)
        while day < interval.end {
            result.append(day)
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return result
    }

    private var maxAmount: Double { daily.values.map(\.double).max() ?? 0 }

    var body: some View {
        let days = days
        let firstWeekday = calendar.firstWeekday
        let weekStarts = Array(Set(days.map { calendar.dateInterval(of: .weekOfYear, for: $0)?.start ?? $0 })).sorted()
        let symbols = calendar.shortWeekdaySymbols
        let rows = (0..<7).map { (firstWeekday - 1 + $0) % 7 }

        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 4) {
                VStack(spacing: 4) {
                    ForEach(rows, id: \.self) { weekday in
                        Text(symbols[weekday])
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(width: 36, height: 44, alignment: .leading)
                    }
                }
                ForEach(weekStarts, id: \.self) { weekStart in
                    VStack(spacing: 4) {
                        ForEach(rows, id: \.self) { weekday in
                            cell(for: days.first {
                                calendar.component(.weekday, from: $0) == weekday + 1 &&
                                (calendar.dateInterval(of: .weekOfYear, for: $0)?.start ?? $0) == weekStart
                            })
                        }
                    }
                }
            }
            legend
        }
    }

    @ViewBuilder
    private func cell(for day: Date?) -> some View {
        if let day {
            let amount = daily[day] ?? 0
            Button { onSelect(day) } label: {
                RoundedRectangle(cornerRadius: 4)
                    .fill(color(for: amount))
                    .frame(width: 44, height: 44)
                    .overlay {
                        Text("\(calendar.component(.day, from: day))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(amount > 0 && step(for: amount) >= 3 ? Color.white : Color.primary)
                    }
            }
            .buttonStyle(.plain)
            .disabled(amount == 0)
            .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
            .accessibilityValue(amount == 0 ? "No spending" : amount.formattedCurrency(symbol: currencySymbol))
        } else {
            Color.clear.frame(width: 44, height: 44)
        }
    }

    private func step(for amount: Decimal) -> Int {
        guard maxAmount > 0 else { return 0 }
        let ratio = amount.double / maxAmount
        return min(Int(ratio * Double(Color.heatmapRamp.count - 1) + 0.5), Color.heatmapRamp.count - 1)
    }

    private func color(for amount: Decimal) -> Color {
        amount > 0 ? Color.heatmapRamp[step(for: amount)] : Color.chartEmptyCell
    }

    private var legend: some View {
        HStack(spacing: 6) {
            Text(Decimal(0).formattedCurrency(symbol: currencySymbol))
            HStack(spacing: 2) {
                ForEach(Color.heatmapRamp.indices, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 2).fill(Color.heatmapRamp[index]).frame(width: 18, height: 10)
                }
            }
            Text(maxAmount.money.formattedCurrency(symbol: currencySymbol))
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Scale from no spending to \(maxAmount.money.formattedCurrency(symbol: currencySymbol)) a day")
    }
}
