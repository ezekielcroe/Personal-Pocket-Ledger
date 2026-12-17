//
//  GroupSummaryRow.swift
//  Pocket Ledger
//
//  A Transactions section's summary, shown in its heading under the title
//  (see GroupSummaryBuilder). Small secondary text on purpose: it should
//  read as part of the heading, never as another transaction.
//

import SwiftUI

struct GroupSummaryRow: View {
    @EnvironmentObject var transactionStore: TransactionStore
    @AppStorage("currencySymbol") private var currencySymbol: String = "$"
    let summary: GroupSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            // With money only in or only out, the heading's own total on
            // the right already says it.
            if summary.income > 0 && summary.spent > 0 {
                Text(figuresText)
            }
            if !summary.topSpending.isEmpty {
                Text(topSpendingText)
            }
            if let comparison = summary.comparison {
                Text(comparisonText(comparison))
            }
        }
        .font(.caption.monospacedDigit())
        .foregroundColor(.secondary)
        .lineLimit(2)
        .multilineTextAlignment(.leading)
        .accessibilityElement(children: .combine)
    }

    /// "In $5,200.00 · Out $1,992.02 · Left $3,207.98".
    private var figuresText: String {
        [
            "In \(summary.income.formattedCurrency(symbol: currencySymbol))",
            "Out \(summary.spent.formattedCurrency(symbol: currencySymbol))",
            "\(summary.leftOver >= 0 ? "Left" : "Over") \(abs(summary.leftOver).formattedCurrency(symbol: currencySymbol))",
        ].joined(separator: " · ")
    }

    /// "Most on 🏠 Housing $1,800.00, 🍜 Food $294.70", or "All on 🍜 Food"
    /// when there's only one category.
    private var topSpendingText: String {
        if summary.topSpending.count == 1, let only = summary.topSpending.first {
            let category = transactionStore.categories.first { $0.id == only.categoryID }
            return "All on " + [category?.emoji, category?.name ?? "Uncategorized"].compactMap { $0 }.joined(separator: " ")
        }
        let parts = summary.topSpending.map { share -> String in
            let category = transactionStore.categories.first { $0.id == share.categoryID }
            let name = [category?.emoji, category?.name ?? "Uncategorized"].compactMap { $0 }.joined(separator: " ")
            return "\(name) \(share.amount.formattedCurrency(symbol: currencySymbol))"
        }
        return "Most on " + parts.joined(separator: ", ")
    }

    /// "$410.00 more than a usual month ($1,780.00)" or "About a usual day ($24.00)".
    private func comparisonText(_ comparison: GroupSummary.Comparison) -> String {
        let usual = comparison.usual.money.formattedCurrency(symbol: currencySymbol)
        let unit = comparison.unit.rawValue
        if comparison.isAboutUsual {
            return "About a usual \(unit) (\(usual)), one-offs left out"
        }
        let gap = abs(comparison.difference).money.formattedCurrency(symbol: currencySymbol)
        return "\(gap) \(comparison.difference > 0 ? "more" : "less") than a usual \(unit) (\(usual)), one-offs left out"
    }
}
