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
            Section {
                Text("Insights answers one question first: am I on track? Everything on the page respects the same period and filters, so the numbers agree with each other — and every number opens to the transactions behind it.")
                    .font(.body)
                    .foregroundColor(.secondary)
                    .padding(.vertical, 4)
            }
            
            Section(header: Text("Where It Went")) {
                GuideDetailRow(icon: "arrow.down.circle.fill", color: .moneyIn,
                               title: "Income",
                               description: "Money that came in, excluding transfers between your own accounts.")
                GuideDetailRow(icon: "cart.fill", color: .flowSpent,
                               title: "Spent",
                               description: "Your outflows. One-offs (transactions flagged as outliers) are shown separately, so an unusual month doesn't look like a bad one.")
                GuideDetailRow(icon: "lock.fill", color: .flowSaved,
                               title: "Saved",
                               description: "Transfers into your Goal accounts, minus anything taken back out. Moving money between two Goals isn't counted.")
                GuideDetailRow(icon: "arrow.down.right.circle.fill", color: .flowDebtPaid,
                               title: "Debt Paid",
                               description: "Transfers into your Debt accounts. Paying off a credit card (a Limit account) isn't counted again — that spending was already counted when you made it.")
                GuideDetailRow(icon: "equal.circle.fill", color: .secondary,
                               title: "Left Over",
                               description: "Income minus spending, saving and debt payments. Negative means you used more than came in.")
            }
            
            Section(header: Text("A Fair Comparison")) {
                GuideDetailRow(icon: "calendar.badge.clock", color: .accentColor,
                               title: "By This Point Last Month",
                               description: "While a period is still in progress, it's compared with the same stretch of the previous one — the 5th against the first five days of last month, not against all of it. Past periods are compared in full.")
                GuideDetailRow(icon: "chart.bar.fill", color: .accentColor,
                               title: "The Trend's Typical Line",
                               description: "The dashed line is the average of the earlier periods in the chart, counting only periods since your first transaction. The lighter bar is the period still in progress.")
            }
            
            Section(header: Text("Can I Trust These Numbers?")) {
                GuideDetailRow(icon: "exclamationmark.circle.fill", color: .caution,
                               title: "The Trust Card",
                               description: "Appears when an account used in the period hasn't been verified against your bank in 30+ days (it shows Check due), or when the period contains plugs. Plugs are never counted as income or spending; the card shows their total so you can see how much was unexplained.")
            }
            
            Section(header: Text("Breakdowns")) {
                GuideDetailRow(icon: "folder.fill", color: .accentColor,
                               title: "Category, Account, Group",
                               description: "Each mode slices the period's spending a different way. Every dollar lands in exactly one row, so the percentages sum to the whole.")
                GuideDetailRow(icon: "text.magnifyingglass", color: .accentColor,
                               title: "Bucket",
                               description: "Slices spending by your remark buckets. Buckets can overlap — one transaction can count toward several — so rows show absolute totals instead of percentages, and the largest bucket sets the bar scale.")
                GuideDetailRow(icon: "questionmark.circle", color: .secondary,
                               title: "Unmatched",
                               description: "Spending that no bucket caught. Tap it to see the words and #tags that come up most in those remarks, and add any of them to a bucket in one tap.")
                GuideDetailRow(icon: "hand.tap.fill", color: .accentColor,
                               title: "Tap Any Row",
                               description: "Opens the exact transactions behind the number, so the list always adds up to the row. Bucket and lookup details also show a trend.")
            }
            
            Section(header: Text("The Remark Lookup")) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("At the bottom of the Insights page. Type any word — a shop, a person, a project — and get its total, count, and average for the current period, plus a trend chart over recent periods.")
                        .font(.subheadline)
                    Divider()
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "plus.circle").foregroundStyle(.tint)
                        Text("Tap Save as Bucket to keep the term as a bucket. Add sibling terms later in Settings → Remark Buckets, and history regroups instantly.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
            
            Section(header: Text("Time Travel")) {
                GuideDetailRow(icon: "chevron.left.circle", color: .accentColor,
                               title: "Period Navigation",
                               description: "The arrows step backward and forward through weeks, months, or years. Tap the date to jump back to the current period.")
                GuideDetailRow(icon: "line.3.horizontal.decrease.circle", color: .accentColor,
                               title: "Filters & Saved Views",
                               description: "Tap the filter button at the top right. Untick accounts or categories, exclude outliers, or set amount limits. Save the combination as a named view — it also remembers the breakdown and Spending/Income setting — and re-apply or update it in one tap.")
            }
        }
        .navigationTitle("Insights")
    }
}
