//
//  InsightsGuideView.swift
//  Pocket Ledger
//
//  Guide: reading the Insights tab.
//

import SwiftUI

// MARK: - Insights

struct InsightsGuideView: View {
    var body: some View {
        List {
            Section(header: Text("Where It Went"),
                    footer: Text("Transfers between your own accounts are never income or spending. Tap any figure to see the transactions behind it.")) {
                GuideDetailRow(icon: "arrow.down.circle.fill", color: .moneyIn,
                               title: "Income",
                               description: "Money that came in.")
                GuideDetailRow(icon: "cart.fill", color: .flowSpent,
                               title: "Spent",
                               description: "Money that went out. One-offs (transactions flagged as outliers) are listed separately.")
                GuideDetailRow(icon: "lock.fill", color: .flowSaved,
                               title: "Saved",
                               description: "Transfers into Goals, minus anything taken back out.")
                GuideDetailRow(icon: "arrow.down.right.circle.fill", color: .flowDebtPaid,
                               title: "Debt Paid",
                               description: "Transfers into Debt accounts. Paying a credit card bill isn't included, because those purchases were already spent.")
                GuideDetailRow(icon: "equal.circle.fill", color: .secondary,
                               title: "Left Over",
                               description: "Income minus everything above.")
            }

            Section(header: Text("Comparisons")) {
                GuideDetailRow(icon: "calendar.badge.clock", color: .accentColor,
                               title: "By This Point Last Month",
                               description: "A period in progress is compared with the same stretch of the previous one.")
                GuideDetailRow(icon: "chart.bar.fill", color: .accentColor,
                               title: "Typical Line",
                               description: "The dashed line in the trend is the average of the earlier periods shown. The lighter bar is still in progress.")
                GuideDetailRow(icon: "exclamationmark.circle.fill", color: .caution,
                               title: "Trust Card",
                               description: "Appears when an account hasn't been checked against your bank in 30 days, or when the period has plugs. Plugs are left out of every figure.")
            }

            Section(header: Text("Breakdowns")) {
                GuideDetailRow(icon: "folder.fill", color: .accentColor,
                               title: "Category, Account, Group",
                               description: "Each dollar lands in exactly one row.")
                GuideDetailRow(icon: "text.magnifyingglass", color: .accentColor,
                               title: "Bucket",
                               description: "One transaction can belong to several buckets, so rows show totals without percentages. Unmatched lists what no bucket caught, with terms you can add.")
                GuideDetailRow(icon: "magnifyingglass", color: .accentColor,
                               title: "Look Up a Remark",
                               description: "Type any word for its total, average and trend. Save it as a bucket to keep it.")
            }

            Section(header: Text("Navigating")) {
                GuideDetailRow(icon: "chevron.left.circle", color: .accentColor,
                               title: "Periods",
                               description: "The arrows step through weeks, months or years. Tap the date to return to now.")
                GuideDetailRow(icon: "line.3.horizontal.decrease.circle", color: .accentColor,
                               title: "Filters and Saved Views",
                               description: "Hide accounts or categories, exclude outliers, or set amount limits, then save the combination as a view.")
            }
        }
        .navigationTitle("Insights")
    }
}
