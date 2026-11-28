//
//  InsightsView+Lookup.swift
//  Pocket Ledger
//
//  Insights: look up any remark term, and save it as a bucket.
//

import SwiftUI

extension InsightsView {

    // MARK: - Remark Lookup

    /// Ad-hoc stats for any remark term: total, count, average, and a trend
    /// over recent periods — all respecting the current filters and toggle.
    /// Computed in the background after a short pause in typing.
    var remarkLookupSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Look Up a Remark")
                    .font(.headline)
                Spacer()
                NavigationLink(destination: ManageBucketsView()) {
                    Text("Buckets")
                        .font(.subheadline)
                }
            }

            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                TextField("e.g. starbucks", text: $viewModel.lookupTerm)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                if !viewModel.lookupTerm.isEmpty {
                    Button {
                        viewModel.lookupTerm = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                    }
                    .accessibilityLabel("Clear lookup")
                }
            }
            .padding(10)
            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            let term = viewModel.lookupTerm.trimmingCharacters(in: .whitespaces)
            if !term.isEmpty, let stats = viewModel.lookup {
                if stats.count == 0 && stats.trend.allSatisfy({ $0.amount == 0 }) {
                    Text("No matching \(viewModel.showsSpending ? "spending" : "income") found.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    NavigationLink {
                        InsightDrillDownView(title: "“\(term)”", subtitle: periodLabel,
                                             transactions: stats.transactions,
                                             trendTerms: [term], insights: viewModel)
                    } label: {
                        HStack(spacing: 0) {
                            lookupStat(label: "Total", value: stats.total.formattedCurrency(symbol: currencySymbol))
                            lookupStat(label: "Count", value: "\(stats.count)")
                            lookupStat(label: "Average", value: stats.average.formattedCurrency(symbol: currencySymbol))
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .buttonStyle(.plain)

                    RemarkTrendChart(points: stats.trend, currencySymbol: currencySymbol)
                        .frame(height: 120)
                }

                bucketSaveRow(for: term)
            }
        }
        .insightCard()
    }

    func lookupStat(label: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.subheadline)
                .fontWeight(.semibold)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    func bucketSaveRow(for term: String) -> some View {
        let owning = transactionStore.remarkBuckets.first { bucket in
            bucket.terms.contains { $0.caseInsensitiveCompare(term) == .orderedSame }
        }

        if let owning {
            Text("In bucket: \(owning.name)")
                .font(.caption)
                .foregroundColor(.secondary)
        } else {
            Button {
                let bucket = RemarkBucket(name: term.capitalized, terms: [term.lowercased()])
                transactionStore.saveBucket(bucket)
            } label: {
                Label("Save as Bucket", systemImage: "plus.circle")
                    .font(.subheadline)
            }
        }
    }
}
