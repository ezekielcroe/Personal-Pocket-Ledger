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
                RemarkTrendChart(points: result.trend, currencySymbol: currencySymbol, typical: result.trendTypical)
                    .frame(height: 150)
            }

            if let typical = result.trendTypical, result.trend.contains(where: { $0.amount != 0 }) {
                Text("Dashed line: your typical \(viewModel.periodNoun), \(typical.formattedCurrency(symbol: currencySymbol)) (average of the earlier \(viewModel.periodNoun)s shown). The lighter bar is still in progress.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal)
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
            .padding(.horizontal)

            if result.breakdown.isEmpty {
                contentUnavailableView
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(result.breakdown) { item in
                        NavigationLink {
                            drillDown(for: item)
                        } label: {
                            BreakdownBarRow(
                                item: item,
                                scale: result.breakdownScale,
                                showsPercentage: result.breakdownShowsPercentages,
                                currencySymbol: currencySymbol
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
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

    var contentUnavailableView: some View {
        VStack(spacing: 12) {
            Image(systemName: "tray")
                .font(.largeTitle)
                .foregroundColor(.secondary)
            if viewModel.breakdownMode == .bucket && transactionStore.remarkBuckets.isEmpty {
                Text("No buckets yet")
                    .foregroundColor(.secondary)
                Text("Search a remark term below and save it as a bucket, or create one directly.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                NavigationLink(destination: ManageBucketsView()) {
                    Text("Manage Buckets")
                        .font(.subheadline)
                }
            } else {
                Text("No data found for this period")
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}
