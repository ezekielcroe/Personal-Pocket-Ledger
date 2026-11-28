//
//  InsightsView+Breakdown.swift
//  Pocket Ledger
//
//  Insights: the trend chart and the breakdown list.
//

import SwiftUI

extension InsightsView {

    // MARK: - Trend

    var trendSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Trend")
                    .font(.headline)
                Spacer()
                // This toggle also drives the breakdown and the lookup below.
                Picker("View", selection: $viewModel.showsSpending) {
                    Text("Spending").tag(true)
                    Text("Income").tag(false)
                }
                .pickerStyle(.segmented)
                .fixedSize()
            }

            if result.trend.allSatisfy({ $0.amount == 0 }) {
                Text("No \(viewModel.showsSpending ? "spending" : "income") in the \(viewModel.periodNoun)s shown")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 150)
            } else {
                RemarkTrendChart(points: result.trend, currencySymbol: currencySymbol, typical: result.trendTypical,
                                 tint: flowTint)
                    .frame(height: 150)
            }

            if let typical = result.trendTypical, result.trend.contains(where: { $0.amount != 0 }) {
                Text("Dashed line: your typical \(viewModel.periodNoun), \(typical.formattedCurrency(symbol: currencySymbol)) (average of the earlier \(viewModel.periodNoun)s shown). The lighter bar is still in progress.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .insightCard()
    }

    /// Spending is drawn in the Spent colour and income in the Income
    /// colour, so the trend and breakdown match the bar above them.
    var flowTint: Color {
        viewModel.showsSpending ? .flowSpent : .flowIncome
    }

    // MARK: - Breakdown

    /// Group mode is pointless with no groups defined — everything would
    /// land in one "Ungrouped" row — so it's hidden until a group exists.
    var availableBreakdownModes: [BreakdownMode] {
        BreakdownMode.allCases.filter { mode in
            mode != .group || !accountStore.accountGroups.isEmpty
        }
    }

    var breakdownSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(viewModel.showsSpending ? "Spending by" : "Income by")
                    .font(.headline)
                Picker("Breakdown", selection: $viewModel.breakdownMode) {
                    ForEach(availableBreakdownModes, id: \.self) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                Spacer()
            }

            if result.breakdown.isEmpty {
                contentUnavailableView
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(result.breakdown) { item in
                        if item.id != result.breakdown.first?.id { Divider() }
                        NavigationLink {
                            drillDown(for: item)
                        } label: {
                            BreakdownBarRow(
                                item: item,
                                scale: result.breakdownScale,
                                showsPercentage: result.breakdownShowsPercentages,
                                currencySymbol: currencySymbol,
                                barTint: flowTint
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .insightCard()
    }

    /// Every row opens to exactly the transactions that make up its amount.
    @ViewBuilder
    func drillDown(for item: AnalyticsItem) -> some View {
        switch item.kind {
        case .category:
            InsightDrillDownView(title: item.name, subtitle: periodLabel,
                                 transactions: item.transactions, emoji: item.emoji)
        case .account:
            InsightDrillDownView(title: item.name, subtitle: periodLabel,
                                 transactions: item.transactions,
                                 account: accountStore.accounts.first(where: { $0.id == item.id }))
        case .group:
            InsightDrillDownView(title: item.name, subtitle: periodLabel,
                                 transactions: item.transactions,
                                 group: accountStore.accountGroups.first(where: { $0.id == item.id }))
        case .ungrouped:
            InsightDrillDownView(title: item.name, subtitle: periodLabel,
                                 transactions: item.transactions,
                                 footnote: "Accounts that aren't in any group.")
        case .bucket:
            let bucket = transactionStore.remarkBuckets.first(where: { $0.id == item.id })
            InsightDrillDownView(title: item.name, subtitle: periodLabel,
                                 transactions: item.transactions,
                                 footnote: bucket.map { "Terms: \($0.terms.joined(separator: ", ")). One transaction can count toward several buckets." },
                                 trendTerms: bucket?.terms,
                                 insights: viewModel)
        case .unmatched:
            InsightDrillDownView(title: "Unmatched", subtitle: periodLabel,
                                 transactions: item.transactions,
                                 footnote: "Not caught by any bucket.",
                                 suggestsBucketTerms: true)
        }
    }

    @ViewBuilder
    var contentUnavailableView: some View {
        if viewModel.breakdownMode == .bucket && transactionStore.remarkBuckets.isEmpty {
            ContentUnavailableView {
                Label("No Buckets Yet", systemImage: "text.magnifyingglass")
            } description: {
                Text("A bucket gathers remarks under one name, like Coffee for every café you visit.")
            } actions: {
                NavigationLink("Create a Bucket", destination: ManageBucketsView())
                    .buttonStyle(.bordered)
            }
        } else if isFilterActive {
            ContentUnavailableView {
                Label("Nothing Matches These Filters", systemImage: "line.3.horizontal.decrease.circle")
            } description: {
                Text("No \(viewModel.showsSpending ? "spending" : "income") in this \(viewModel.periodNoun) passes the current filters.")
            } actions: {
                Button("Clear All Filters") { viewModel.resetFilters() }
                    .buttonStyle(.bordered)
            }
        } else {
            ContentUnavailableView {
                Label("No \(viewModel.showsSpending ? "spending" : "income") this \(viewModel.periodNoun)",
                      systemImage: "tray")
            } description: {
                Text("Transactions you record show up here, broken down by \(viewModel.breakdownMode.rawValue.lowercased()).")
            } actions: {
                if viewModel.supportsNavigation {
                    Button("Show Previous \(viewModel.periodNoun.capitalized)") { viewModel.goBack() }
                        .buttonStyle(.bordered)
                }
            }
        }
    }
}
