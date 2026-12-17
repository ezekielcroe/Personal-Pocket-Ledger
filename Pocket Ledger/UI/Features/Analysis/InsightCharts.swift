//
//  InsightCharts.swift
//  Pocket Ledger
//
//  The charts on the Insights page and item detail. Shared rules:
//  - Bars at most 24pt thick with 4pt rounded ends; lines 2pt; dots 8pt
//    with a 2pt ring in the card's surface colour.
//  - Typical bands are a 10% wash of the series hue; reference lines are
//    1.5pt dashed in the secondary colour. Their name and number sit in a
//    key under the chart (ChartKey), never inside the plot, where they
//    collided with bars.
//  - Every chart leaves headroom above its tallest mark for end labels.
//  - Tapping selects a mark to reveal its figure; it never navigates.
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

/// The y-range for marks between `low` and `high`, with room above the
/// tallest for its label (and below zero, when there are negatives).
func chartDomain(_ values: [Double], headroom: Double = 0.18) -> ClosedRange<Double> {
    let high = max(values.max() ?? 0, 1), low = min(values.min() ?? 0, 0)
    let pad = (high - low) * headroom
    return (low < 0 ? low - pad : 0)...(high + pad)
}

/// One entry in a chart's key: a swatch (or a dashed line) and its words.
struct ChartKeyItem: Identifiable {
    enum Swatch { case fill(Color), dashed, hollowDot }
    let swatch: Swatch
    let text: String
    var id: String { text }
}

/// The key under a chart. Text stays in the normal colours; identity comes
/// from the swatch beside it.
struct ChartKey: View {
    let items: [ChartKeyItem]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) { entries }
            VStack(alignment: .leading, spacing: 4) { entries }
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(.secondary)
    }

    private var entries: some View {
        ForEach(items) { item in
            HStack(spacing: 6) {
                swatch(item.swatch)
                Text(item.text).fixedSize()
            }
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder
    private func swatch(_ swatch: ChartKeyItem.Swatch) -> some View {
        switch swatch {
        case .fill(let color):
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 10, height: 10)
        case .dashed:
            Rectangle().stroke(Color.chartReference, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                .frame(width: 16, height: 0.5)
        case .hollowDot:
            Circle().strokeBorder(Color.primary, lineWidth: 2).frame(width: 10, height: 10)
        }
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
/// Over from zero. Floating steps carry a signed label (+ up, − down).
/// Money from Goals is drawn as an outlined blue column: Goal money, but
/// coming in, so it can't be mistaken for the solid Saved column.
/// Tapping a column opens what's behind it.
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
                    .foregroundStyle(fill(for: column))
                    .cornerRadius(ChartMetrics.barCorner)
                    .annotation(position: column.end >= column.start ? .top : .bottom, spacing: 4) {
                        Text(label(for: column))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.primary)
                            .fixedSize()
                    }
                    .accessibilityLabel(column.isOverspent ? "Overspent" : column.kind.title)
                    .accessibilityValue(accessibilityValue(for: column))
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
                            // Two-word names take two lines, so six
                            // columns fit a phone without touching.
                            Text(title.replacingOccurrences(of: " ", with: "\n"))
                                .multilineTextAlignment(.center)
                                .fixedSize()
                        }
                    }
                }
                .font(.caption)
            }
        }
        .chartYScale(domain: yDomain)
        .chartOverlay { proxy in
            outlines(proxy)
        }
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

    private func fill(for column: WaterfallColumn) -> Color {
        if column.isOverspent { return .problem }
        if column.kind == .fromGoals { return column.kind.tint.opacity(0.18) }
        return column.kind.tint
    }

    /// "+$500.00" and "−$2,191.74" for steps; plain amounts for the two
    /// columns that stand on zero.
    private func label(for column: WaterfallColumn) -> String {
        let amount = column.amount.formattedCurrency(symbol: currencySymbol)
        guard column.isFloating, column.amount != 0 else { return amount }
        return (column.stepsUp ? "+" : "−") + amount
    }

    private func accessibilityValue(for column: WaterfallColumn) -> String {
        let amount = column.amount.formattedCurrency(symbol: currencySymbol)
        guard column.isFloating, column.amount != 0 else { return amount }
        return column.stepsUp ? "adds \(amount)" : "takes away \(amount)"
    }

    /// The outline around the From Goals column. Swift Charts bars take a
    /// fill but no stroke, so it's drawn over the plot at the bar's frame.
    private func outlines(_ proxy: ChartProxy) -> some View {
        GeometryReader { geo in
            if let plot = proxy.plotFrame {
                let origin = geo[plot].origin
                ForEach(columns.filter { $0.kind == .fromGoals && $0.amount > 0 }) { column in
                    if let x = proxy.position(forX: column.kind.title),
                       let top = proxy.position(forY: max(column.start, column.end).double),
                       let bottom = proxy.position(forY: min(column.start, column.end).double) {
                        RoundedRectangle(cornerRadius: ChartMetrics.barCorner)
                            .strokeBorder(column.kind.tint, lineWidth: 2)
                            .frame(width: ChartMetrics.maxBarWidth, height: max(bottom - top, 4))
                            .position(x: origin.x + x, y: origin.y + (top + bottom) / 2)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
                    .accessibilityLabel("Spent so far")
                    .accessibilityValue(pace.spentSoFar.formattedCurrency(symbol: currencySymbol))
            }
        }
        .chartXScale(domain: 0...1)
        .chartYScale(domain: chartDomain(pace.band.map(\.upper) + pace.line.map(\.amount), headroom: 0.08))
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
/// axis or by tapping, which reveals the figure. Tap it again to clear.
struct TrendColumnsChart: View {
    let bars: [TrendBar]
    let typical: RobustStats.Typical?
    let tint: Color
    let currencySymbol: String
    var title: String = "Trend"
    @Binding var selection: Date?

    var body: some View {
        Chart {
            if let typical {
                RectangleMark(yStart: .value("Low", typical.lower), yEnd: .value("High", typical.upper))
                    .foregroundStyle(tint.opacity(ChartMetrics.bandOpacity))
                    .accessibilityHidden(true)
                RuleMark(y: .value("Typical", typical.median))
                    .foregroundStyle(Color.chartReference)
                    .lineStyle(ChartMetrics.referenceStroke)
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
        .chartYScale(domain: chartDomain(bars.map(\.value) + bars.compactMap(\.lastYear)
                                         + [typical?.upper ?? 0]))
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
            SelectionTapOverlay(proxy: proxy, labels: bars.map { ($0.label, $0.start) }, selection: $selection)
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

/// Tap a period to select it, the same one again (or empty space) to clear.
struct SelectionTapOverlay: View {
    let proxy: ChartProxy
    let labels: [(label: String, start: Date)]
    @Binding var selection: Date?

    var body: some View {
        GeometryReader { geo in
            Rectangle().fill(.clear).contentShape(Rectangle())
                .onTapGesture { location in
                    guard let plot = proxy.plotFrame else { return }
                    let x = location.x - geo[plot].origin.x
                    let tapped: Date? = proxy.value(atX: x, as: String.self)
                        .flatMap { label in labels.first { $0.label == label }?.start }
                    selection = (tapped == selection) ? nil : tapped
                    Haptics.selectionChanged()
                }
        }
    }
}

// MARK: - Income and Spending

/// One period's income and spending, side by side.
struct IncomeSpendingPoint: Identifiable {
    let label: String
    let start: Date
    let income: Double
    let spent: Double
    let isInProgress: Bool
    var leftOver: Double { income - spent }
    var id: Date { start }
}

/// Paired columns per period: income in green, spending in orange. Tapping
/// a period reveals its figures under the chart.
struct IncomeSpendingChart: View {
    let points: [IncomeSpendingPoint]
    let currencySymbol: String
    @Binding var selection: Date?

    var body: some View {
        Chart {
            ForEach(points) { point in
                ForEach([("Income", point.income), ("Spent", point.spent)], id: \.0) { series, value in
                    BarMark(x: .value("Period", point.label), y: .value("Amount", value),
                            width: .fixed(points.count <= 6 ? 14 : 8))
                        .position(by: .value("Flow", series), axis: .horizontal, span: .ratio(0.7))
                        .foregroundStyle(by: .value("Flow", series))
                        .cornerRadius(ChartMetrics.barCorner)
                        .opacity(opacity(for: point))
                        .accessibilityLabel("\(point.label)\(point.isInProgress ? ", so far" : ""), \(series)")
                        .accessibilityValue(value.money.formattedCurrency(symbol: currencySymbol))
                }
            }
        }
        .chartForegroundStyleScale(["Income": Color.flowIncome, "Spent": Color.flowSpent])
        .chartLegend(.hidden)
        .chartYScale(domain: chartDomain(points.flatMap { [$0.income, $0.spent] }, headroom: 0.08))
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
            SelectionTapOverlay(proxy: proxy, labels: points.map { ($0.label, $0.start) }, selection: $selection)
        }
        .accessibilityChartDescriptor(IncomeSpendingDescriptor(points: points, currencySymbol: currencySymbol))
    }

    private func opacity(for point: IncomeSpendingPoint) -> Double {
        if let selection, selection != point.start { return 0.35 }
        return point.isInProgress ? 0.55 : 1
    }
}

/// Two series for Audio Graphs.
struct IncomeSpendingDescriptor: AXChartDescriptorRepresentable {
    let points: [IncomeSpendingPoint]
    let currencySymbol: String

    func makeChartDescriptor() -> AXChartDescriptor {
        let values = points.flatMap { [$0.income, $0.spent] }
        let symbol = currencySymbol
        let x = AXCategoricalDataAxisDescriptor(title: "Period", categoryOrder: points.map(\.label))
        let y = AXNumericDataAxisDescriptor(title: "Amount", range: 0...max(values.max() ?? 1, 1),
                                            gridlinePositions: []) {
            symbol + $0.formatted(.number.precision(.fractionLength(0)))
        }
        let income = AXDataSeriesDescriptor(name: "Income", isContinuous: false,
                                            dataPoints: points.map { AXDataPoint(x: $0.label, y: $0.income) })
        let spent = AXDataSeriesDescriptor(name: "Spent", isContinuous: false,
                                           dataPoints: points.map { AXDataPoint(x: $0.label, y: $0.spent) })
        return AXChartDescriptor(title: "Income and spending", summary: nil, xAxis: x, yAxis: y,
                                 additionalAxes: [], series: [income, spent])
    }
}

// MARK: - Mover Bar

/// This period as a bar, with a tick and the word "usual" where your usual
/// amount sits, so the gap reads at a glance.
struct MoverBar: View {
    let current: Double
    let usual: Double
    let tint: Color

    var body: some View {
        GeometryReader { geo in
            let scale = max(current, usual, 1) * 1.08
            let width = geo.size.width
            ZStack(alignment: .topLeading) {
                Capsule().fill(Color.chartEmptyCell).frame(height: 8)
                Capsule().fill(tint).frame(width: max(width * current / scale, 4), height: 8)
                Rectangle()
                    .fill(Color.primary)
                    .frame(width: 2, height: 14)
                    .offset(x: width * usual / scale - 1, y: -3)
                Text("usual")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize()
                    .offset(x: min(max(width * usual / scale - 14, 0), width - 32), y: 12)
            }
        }
        .frame(height: 30)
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
            }
        }
        .chartYScale(domain: chartDomain(values.compactMap { $0 } + [median ?? 0], headroom: 0.08))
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

// MARK: - Spending Calendar

/// Each day of the period as a cell in an ordinary calendar (weekdays across
/// the top), coloured on the Spent ramp. Cells stretch to the card, so a
/// month fits a phone; tap a day with spending to see it.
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

    /// The amount that gets the darkest shade: the 90th percentile of days
    /// with spending, so one rent-sized day doesn't leave every other day
    /// on the palest step. Days above it share the darkest shade.
    private var scaleTop: Double {
        let values = daily.values.map(\.double).filter { $0 > 0 }
        guard values.count >= 5 else { return maxAmount }
        return max(RobustStats.percentile(values, 0.9) ?? maxAmount, 1)
    }

    /// Blank cells before the first day, so it lands under its weekday.
    private var leadingBlanks: Int {
        guard let first = days.first else { return 0 }
        return (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
    }

    var body: some View {
        let symbols = calendar.veryShortWeekdaySymbols
        let order = (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 }
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(order, id: \.self) { weekday in
                    Text(symbols[weekday])
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                ForEach(0..<leadingBlanks, id: \.self) { _ in Color.clear.aspectRatio(1, contentMode: .fit) }
                ForEach(days, id: \.self) { day in cell(for: day) }
            }
            legend
        }
    }

    private func cell(for day: Date) -> some View {
        let amount = daily[day] ?? 0
        return Button { onSelect(day) } label: {
            RoundedRectangle(cornerRadius: 4)
                .fill(color(for: amount))
                .aspectRatio(1, contentMode: .fit)
                .frame(minHeight: 36)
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
    }

    private func step(for amount: Decimal) -> Int {
        guard scaleTop > 0 else { return 0 }
        let ratio = min(amount.double / scaleTop, 1)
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
            Text(scaleTop.money.formattedCurrency(symbol: currencySymbol) + (scaleTop < maxAmount ? " or more" : ""))
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Scale from no spending to \(scaleTop.money.formattedCurrency(symbol: currencySymbol))\(scaleTop < maxAmount ? " or more" : "") a day")
    }
}
