//
//  InsightsView+Summary.swift
//  Pocket Ledger
//
//  Insights: the trust card, where the money went, and the
//  comparison with the previous period.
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

    // MARK: - Where It Went (Four Pillars)

    var hasGoalAccounts: Bool {
        accountStore.accounts.contains { $0.accountType == .goal && !$0.isArchived }
    }

    var hasDebtAccounts: Bool {
        accountStore.accounts.contains { $0.accountType == .debt && !$0.isArchived }
    }

    var flowsCard: some View {
        let flows = result.flows
        let previous = result.comparison?.flows

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Where It Went")
                    .font(.headline)
                Spacer()
                if viewModel.isLoading {
                    ProgressView().controlSize(.small)
                }
            }

            if flows.isEmpty {
                Text("No transactions in this period")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            } else {
                AllocationBar(flows: flows)
                    .frame(height: 10)
                    .accessibilityHidden(true)

                flowRow(title: "Income", amount: flows.income, color: .moneyIn, amountColor: .moneyIn,
                        comparison: comparisonLine(current: flows.income, previous: previous?.income, higherIsBetter: true),
                        transactions: result.detail.income)

                flowRow(title: "Spent", amount: flows.spent, color: FlowColor.spent,
                        comparison: comparisonLine(current: flows.spent, previous: previous?.spent, higherIsBetter: false),
                        transactions: result.detail.spending)

                if flows.spentOneOff > 0 {
                    // One-offs shown, not hidden behind a filter: the
                    // difference between a bad month and an unusual one.
                    flowRow(title: "of which one-offs", amount: flows.spentOneOff, color: nil,
                            detail: "Typical spending: \(flows.spentTypical.formattedCurrency(symbol: currencySymbol))",
                            transactions: result.detail.oneOffs, isSubRow: true,
                            footnote: "Transactions flagged as outliers. Flag one-offs when you record them to keep \"typical\" honest.")
                }

                if hasGoalAccounts || flows.savedIn > 0 || flows.savedOut > 0 {
                    flowRow(title: "Saved", amount: flows.savedNet, color: FlowColor.saved,
                            detail: flows.savedOut > 0
                                ? "In \(flows.savedIn.formattedCurrency(symbol: currencySymbol)) · Taken out \(flows.savedOut.formattedCurrency(symbol: currencySymbol))"
                                : nil,
                            comparison: comparisonLine(current: flows.savedNet, previous: previous?.savedNet, higherIsBetter: true),
                            transactions: result.detail.saving, totalOverride: flows.savedNet,
                            footnote: "Transfers into your Goal accounts, minus anything taken out of them.")
                }

                if hasDebtAccounts || flows.debtPaid > 0 {
                    flowRow(title: "Debt Paid", amount: flows.debtPaid, color: FlowColor.debtPaid,
                            comparison: comparisonLine(current: flows.debtPaid, previous: previous?.debtPaid, higherIsBetter: true),
                            transactions: result.detail.debt,
                            footnote: "Transfers into your Debt accounts. Every one shrinks a balance toward zero.")
                }

                Divider()

                leftOverRow(flows.leftOver)
            }
        }
        .insightCard()
    }

    @ViewBuilder
    func flowRow(title: String, amount: Decimal, color: Color?,
                         amountColor: Color = .primary,
                         detail: String? = nil,
                         comparison: ComparisonLine? = nil,
                         transactions: [Transaction],
                         totalOverride: Decimal? = nil,
                         isSubRow: Bool = false,
                         footnote: String? = nil) -> some View {
        NavigationLink {
            InsightDrillDownView(title: isSubRow ? "One-offs" : title,
                                 subtitle: periodLabel,
                                 transactions: transactions,
                                 totalOverride: totalOverride,
                                 footnote: footnote)
        } label: {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        // The key to the bar above. Income is the whole bar, so its dot is the money-in green.
                        Circle().fill(color ?? .clear).frame(width: 8, height: 8)
                            .accessibilityHidden(true)
                        Text(title)
                            .font(isSubRow ? .caption : .subheadline)
                            .foregroundColor(isSubRow ? .secondary : .primary)
                    }
                    if let detail {
                        Text(detail)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .padding(.leading, 14)
                    }
                    if let comparison {
                        HStack(spacing: 3) {
                            Image(systemName: comparison.symbol)
                            Text(comparison.text)
                        }
                        .font(.caption)
                        .foregroundColor(comparison.color)
                        .padding(.leading, 14)
                    }
                }
                Spacer()
                Text(amount.formattedCurrency(symbol: currencySymbol))
                    .font(isSubRow ? .caption.monospacedDigit() : .subheadline.weight(.semibold).monospacedDigit())
                    .foregroundColor(isSubRow ? .secondary : amountColor)
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundColor(.secondary.opacity(0.6))
            }
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
    }

    func leftOverRow(_ leftOver: Decimal) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(leftOver >= 0 ? "Left Over" : "Overspent")
                    .font(.subheadline.weight(.semibold))
                Text("Income minus spending, saving and debt payments")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
            Text(abs(leftOver).formattedCurrency(symbol: currencySymbol))
                .font(.title3.weight(.semibold).monospacedDigit())
                .foregroundColor(leftOver >= 0 ? .primary : .problem)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Comparison

    struct ComparisonLine {
        let text: String
        let symbol: String
        let color: Color
    }

    /// "↑ $510 by this point last month" while the period is in progress
    /// (a fair comparison), or "↓ $2,900 previous month" for past periods.
    func comparisonLine(current: Decimal, previous: Decimal?, higherIsBetter: Bool) -> ComparisonLine? {
        // Nothing last time means there's nothing to compare against;
        // "↑ $0.00 last month" says nothing useful.
        guard let comparison = result.comparison, let previous, previous != 0 else { return nil }

        let noun = viewModel.periodNoun
        let phrase = comparison.isLikeForLike ? "by this point last \(noun)" : "previous \(noun)"
        let text = "\(previous.formattedCurrency(symbol: currencySymbol)) \(phrase)"

        if current == previous {
            return ComparisonLine(text: text, symbol: "equal", color: .secondary)
        }
        // Direction is shown by the arrow; spending more than last month
        // isn't an error, so the line stays neutral.
        let isUp = current > previous
        return ComparisonLine(text: text,
                              symbol: isUp ? "arrow.up" : "arrow.down",
                              color: .secondary)
    }
}
