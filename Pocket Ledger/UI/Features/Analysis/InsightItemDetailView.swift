//
//  InsightItemDetailView.swift
//  Pocket Ledger
//
//  Explore one item: a category, account, person, tag, bucket or flow.
//  Its own screen with its own window (6, 12 or 24 periods), so the page's
//  charts never need a date range of their own. Uses the page's period,
//  filters and Spending/Income view.
//

import SwiftUI

struct InsightItemDetailView: View {
    @EnvironmentObject var accountStore: AccountStore
    @AppStorage("currencySymbol") private var currencySymbol: String = "$"

    let key: InsightItemKey
    let title: String
    var emoji: String = ""
    @ObservedObject var insights: InsightsViewModel
    /// Optional link to the full account or group screen.
    var account: Account? = nil
    var group: AccountGroup? = nil

    @State private var window = 6
    @State private var detail: ItemDetailResult?
    @State private var selection: Date?

    private var noun: String { insights.periodNoun }
    private var current: ItemDetailResult.Point? { detail?.points.last }

    private var tint: Color {
        if case .flow(let kind) = key { return kind.tint }
        return insights.showsSpending ? .flowSpent : .flowIncome
    }

    var body: some View {
        List {
            Section {
                header
                    .listRowBackground(Color.clear)
            }

            if insights.supportsNavigation {
                Section {
                    Picker("Periods", selection: $window) {
                        Text("6 \(noun.capitalized)s").tag(6)
                        Text("12 \(noun.capitalized)s").tag(12)
                        Text("24 \(noun.capitalized)s").tag(24)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
            }

            if let detail, !detail.points.isEmpty {
                trendSection(detail)
                if showsFrequency { frequencySection(detail) }
            }

            transactionSections
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let account {
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink("Account") { AccountDetailView(account: account) }
                }
            } else if let group {
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink("Group") { AccountGroupDetailView(group: group) }
                }
            }
        }
        .task(id: window) {
            detail = await insights.itemDetail(key, window: window)
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(spacing: 6) {
            if !emoji.isEmpty {
                Text(emoji).font(.largeTitle)
            }
            Text((current?.amount ?? 0).money.formattedCurrency(symbol: currencySymbol))
                .font(.heroAmount)
            let count = detail?.transactions.count ?? 0
            Text("\(count) transaction\(count == 1 ? "" : "s") · \(periodLabel)")
                .font(.subheadline)
                .foregroundColor(.secondary)
            if let drift = driftText {
                Text(drift)
                    .font(.subheadline.monospacedDigit())
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    private var periodLabel: String {
        insights.timeRange == .allTime ? "All time" : Formatters.formatInterval(insights.currentDateInterval)
    }

    /// "+$40 a month over 12 months", when the slope is clear of noise.
    private var driftText: String? {
        guard let drift = detail?.drift else { return nil }
        let sign = drift > 0 ? "+" : "−"
        return "\(sign)\(abs(drift).money.formattedCurrency(symbol: currencySymbol)) a \(noun) over \(window) \(noun)s"
    }

    // MARK: - Trend

    private func trendSection(_ detail: ItemDetailResult) -> some View {
        let bars = detail.points.map {
            TrendBar(label: $0.label, start: $0.interval.start, value: $0.amount,
                     isInProgress: $0.isInProgress, lastYear: $0.lastYear)
        }
        return Section {
            TrendColumnsChart(bars: bars, typical: detail.typical, tint: tint,
                              currencySymbol: currencySymbol, title: title, selection: $selection)
                .frame(height: 190)
                .padding(.top, 8)
            ChartKey(items: trendKey(detail, bars: bars))
                .padding(.bottom, 4)
            if let selected = bars.first(where: { $0.start == selection }) {
                Text("\(selected.label)\(selected.isInProgress ? " so far" : ""): \(selected.value.money.formattedCurrency(symbol: currencySymbol))"
                     + (selected.lastYear.map { " · last year \($0.money.formattedCurrency(symbol: currencySymbol))" } ?? ""))
                    .font(.subheadline.monospacedDigit())
            }
        } header: {
            Text("Trend")
        } footer: {
            Text(trendFooter(detail))
        }
    }

    private func trendKey(_ detail: ItemDetailResult, bars: [TrendBar]) -> [ChartKeyItem] {
        var items: [ChartKeyItem] = []
        if let typical = detail.typical {
            items.append(ChartKeyItem(swatch: .dashed,
                                      text: "Typical \(typical.median.money.formattedCurrency(symbol: currencySymbol))"))
        }
        if bars.contains(where: { $0.lastYear != nil }) {
            items.append(ChartKeyItem(swatch: .hollowDot, text: "Same \(noun) last year"))
        }
        return items
    }

    private func trendFooter(_ detail: ItemDetailResult) -> String {
        var parts: [String] = ["Tap a column to see its amount."]
        if detail.typical != nil {
            parts.append("The shaded band is the usual range in earlier \(noun)s, one-offs left out; columns outside it show their amount.")
        }
        return parts.joined(separator: " ")
    }

    // MARK: - Frequency × Ticket

    /// Visits and average ticket per period. Two charts, because they use
    /// two scales.
    private var showsFrequency: Bool {
        if case .flow(.leftOver) = key { return false }
        return true
    }

    private func frequencySection(_ detail: ItemDetailResult) -> some View {
        let labels = detail.points.map(\.label)
        return Section {
            VStack(alignment: .leading, spacing: 4) {
                Text("Transactions per \(noun)")
                    .font(.subheadline)
                SmallColumnChart(title: "Transactions", labels: labels,
                                 values: detail.points.map { Double($0.count) },
                                 median: detail.typicalCount,
                                 format: { "\(Int($0.rounded()))" })
                    .frame(height: 90)
            }
            .padding(.vertical, 4)
            VStack(alignment: .leading, spacing: 4) {
                Text("Average amount")
                    .font(.subheadline)
                SmallColumnChart(title: "Average", labels: labels,
                                 values: detail.points.map(\.average),
                                 median: detail.typicalAverage,
                                 format: { compactMoney($0, symbol: currencySymbol) })
                    .frame(height: 90)
            }
            .padding(.vertical, 4)
        } header: {
            Text("How Often and How Much")
        }
    }

    // MARK: - Transactions

    @ViewBuilder
    private var transactionSections: some View {
        let transactions = detail?.transactions ?? []
        if case .flow(.spent) = key, transactions.contains(where: \.isOutlier) {
            // One-offs as a labelled split: the difference between a bad
            // month and an unusual one.
            let oneOffs = transactions.filter(\.isOutlier)
            Section {
                rows(oneOffs)
            } header: {
                Text("One-offs · \(total(oneOffs).formattedCurrency(symbol: currencySymbol))")
            } footer: {
                Text("Flagged as one-offs. They're left out of typical figures.")
            }
            Section {
                rows(transactions.filter { !$0.isOutlier })
            } header: {
                Text("Everything Else · \(total(transactions.filter { !$0.isOutlier }).formattedCurrency(symbol: currencySymbol))")
            }
        } else if case .flow(.leftOver) = key {
            Section {
                Text("Left Over is income minus spending, saving and debt payments, so no transactions sit behind it.")
                    .foregroundColor(.secondary)
            }
        } else {
            Section(header: Text("Transactions")) {
                if transactions.isEmpty {
                    Text("Nothing in this \(noun)")
                        .foregroundColor(.secondary)
                } else {
                    rows(transactions)
                }
            }
        }
    }

    private func rows(_ transactions: [Transaction]) -> some View {
        ForEach(transactions) { transaction in
            NavigationLink(destination: TransactionDetailView(transaction: transaction)) {
                TransactionRow(transaction: transaction)
            }
        }
    }

    private func total(_ transactions: [Transaction]) -> Decimal {
        transactions.reduce(Decimal(0)) { $0 + $1.amount }
    }
}
