//
//  InsightsView+Summary.swift
//  Pocket Ledger
//
//  Insights: the trust banner and Where It Went (the waterfall and the
//  rates beside it).
//

import SwiftUI

extension InsightsView {

    // MARK: - Trust

    /// Shown only when something undermines the figures: accounts used this
    /// period that are overdue for verification, or plugs in the period.
    var trustCard: some View {
        let trust = result.trust
        return VStack(alignment: .leading, spacing: 8) {
            // Orange text on white fails contrast, so only the icon is
            // tinted; the words stay in the normal text colour.
            Label {
                Text("Some numbers may be incomplete")
            } icon: {
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(Color.caution)
            }
            .font(.subheadline.weight(.semibold))

            if !trust.overdueAccountNames.isEmpty {
                Text(overdueSentence(trust.overdueAccountNames))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            if !trust.plugTransactions.isEmpty {
                NavigationLink {
                    InsightDrillDownView(
                        title: "Plugs",
                        subtitle: periodLabel,
                        transactions: trust.plugTransactions,
                        footnote: "Adjustments added by Reconcile to match your bank. They're left out of every figure on this page."
                    )
                } label: {
                    HStack {
                        Text("Plugs this \(viewModel.periodNoun): \(trust.plugTotal.formattedCurrency(symbol: currencySymbol))")
                            .font(.caption)
                            .foregroundColor(.primary)
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }

            Button("Reconcile Now") { showingReconcile = true }
                .font(.subheadline.weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .insightCard()
    }

    func overdueSentence(_ names: [String]) -> String {
        switch names.count {
        case 1:
            return "\(names[0]) hasn't been verified against your bank in 30+ days."
        case 2, 3:
            let list = names.dropLast().joined(separator: ", ") + " and " + names.last!
            return "\(list) haven't been verified against your bank in 30+ days."
        default:
            return "\(names.count) accounts used this \(viewModel.periodNoun) haven't been verified against your bank in 30+ days."
        }
    }

    // MARK: - Where It Went

    var hasGoalAccounts: Bool {
        accountStore.accounts.contains { $0.accountType == .goal && !$0.isArchived }
    }

    var whereItWentCard: some View {
        let flows = result.flows
        return VStack(alignment: .leading, spacing: 12) {
            Text("Where It Went")
                .font(.headline)

            ZStack {
                WaterfallChart(columns: result.waterfall, currencySymbol: currencySymbol) { kind in
                    openedItem = OpenedItem(key: .flow(kind), title: kind.title)
                }
                .opacity(flows.isEmpty ? 0 : 1)
                // The frame stays in place when there's nothing to draw.
                if flows.isEmpty {
                    Text("No transactions in this \(viewModel.periodNoun)")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            }
            .frame(height: 200)

            if flows.spentOneOff > 0 {
                Text("Spent includes \(flows.spentOneOff.formattedCurrency(symbol: currencySymbol)) in one-offs.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            if flows.leftOver > 0, hasGoalAccounts {
                Button {
                    goalTransfer = GoalTransfer(amount: flows.leftOver)
                } label: {
                    Label("Move to a Goal", systemImage: "arrow.right.circle")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .accessibilityHint("Opens a transfer of \(flows.leftOver.formattedCurrency(symbol: currencySymbol)) for you to confirm")
            }

            if !flows.isEmpty {
                Divider()
                ratesSection
            }
        }
        .insightCard()
    }

    // MARK: - Rates

    @ViewBuilder
    var ratesSection: some View {
        if result.rates.isEmpty {
            Text("No income this \(viewModel.periodNoun), so there are no shares of it to show.")
                .font(.subheadline)
                .foregroundColor(.secondary)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text("Share of Income")
                    .font(.subheadline.weight(.semibold))
                ForEach(result.rates) { row in
                    RateMeterRow(row: row)
                }
                if result.rates.contains(where: { $0.typical != nil }) {
                    Text("The tick marks your usual share in earlier \(viewModel.periodNoun)s.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                if let sentence = savingsSentence {
                    Text(sentence)
                        .font(.subheadline)
                }
            }
        }
    }

    /// "You saved 18% of income, above your usual 10–14%." Only when the
    /// rate leaves its usual range.
    var savingsSentence: String? {
        guard let range = result.savingsRange,
              let saved = result.rates.first(where: { $0.kind == .saved }) else { return nil }
        let rate = saved.rate
        guard rate < range.lower || rate > range.upper else { return nil }
        func pct(_ value: Double) -> Int { Int((value * 100).rounded()) }
        let direction = rate > range.upper ? "above" : "below"
        let usual = pct(range.lower) == pct(range.upper)
            ? "\(pct(range.lower))%" : "\(pct(range.lower))–\(pct(range.upper))%"
        return "You saved \(pct(rate))% of income, \(direction) your usual \(usual)."
    }
}
