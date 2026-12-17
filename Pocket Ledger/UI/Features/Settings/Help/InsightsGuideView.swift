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
                    footer: Text("Transfers between your own accounts are never income or spending. Tap a column to see what's behind it.")) {
                GuideDetailRow(icon: "arrow.down.circle.fill", color: .flowIncome,
                               title: "Income",
                               description: "Money that came in. The first column starts from zero.")
                GuideDetailRow(icon: "cart.fill", color: .flowSpent,
                               title: "Spent",
                               description: "Money that went out, one-offs included. A line under the chart says how much were one-offs.")
                GuideDetailRow(icon: "lock.fill", color: .flowSaved,
                               title: "Saved and From Goals",
                               description: "Transfers into Goals step down; money taken back out of a Goal steps up.")
                GuideDetailRow(icon: "arrow.down.right.circle.fill", color: .flowDebtPaid,
                               title: "Debt Paid",
                               description: "Transfers into Debt accounts. Paying a credit card bill isn't included, because those purchases were already spent.")
                GuideDetailRow(icon: "equal.circle.fill", color: .flowLeftOver,
                               title: "Left Over",
                               description: "What you kept. It drops below zero, in red and marked Overspent, when more went out than came in. Move to a Goal sets up a transfer for you to confirm.")
                GuideDetailRow(icon: "percent", color: .secondary,
                               title: "Share of Income",
                               description: "Each flow as a share of income. The tick marks your usual share.")
            }

            Section(header: Text("What's Usual")) {
                GuideDetailRow(icon: "sparkles", color: .secondary,
                               title: "What Changed",
                               description: "Up to five things that moved furthest from their usual, against your last six months or eight weeks at the same point. It appears once there are three periods to compare.")
                GuideDetailRow(icon: "speedometer", color: .secondary,
                               title: "Pace",
                               description: "While a period runs: spending so far against where past periods usually were by now, and the range it's likely to end in.")
                GuideDetailRow(icon: "chart.bar.fill", color: .secondary,
                               title: "Trend",
                               description: "Pick a flow to draw. The shaded band is your usual range and the dashed line its middle, one-offs left out. Tap a column for its figure, and again to go to that period.")
                GuideDetailRow(icon: "exclamationmark.circle.fill", color: .caution,
                               title: "Trust Card",
                               description: "Appears when an account hasn't been checked against your bank in 30 days, or when the period has plugs. Plugs are left out of every figure.")
            }

            Section(header: Text("Breakdowns")) {
                GuideDetailRow(icon: "folder.fill", color: .secondary,
                               title: "Category, Account, Group",
                               description: "Each dollar lands in exactly one row.")
                GuideDetailRow(icon: "person.2", color: .secondary,
                               title: "Who, Place, Tag and Bucket",
                               description: "One transaction can count in several rows, so these show totals without percentages. Search narrows the list. Older remarks count as tags once they've been used twice.")
                GuideDetailRow(icon: "chart.xyaxis.line", color: .secondary,
                               title: "Item Detail",
                               description: "Tap a row for its own screen: 6, 12 or 24 periods, how often and how much, and any steady drift up or down.")
                GuideDetailRow(icon: "repeat", color: .secondary,
                               title: "Bills & Subscriptions",
                               description: "Payments to the same Who at a steady rhythm and price, found from your history.")
            }

            Section(header: Text("Navigating")) {
                GuideDetailRow(icon: "chevron.left.circle", color: .secondary,
                               title: "Periods",
                               description: "The arrows step through weeks, months or years. Tap the date to return to now. Spending and Income switch every card at once.")
                GuideDetailRow(icon: "line.3.horizontal.decrease.circle", color: .secondary,
                               title: "Filters and Saved Views",
                               description: "Hide accounts or categories, exclude outliers, or set amount limits, then save the combination as a view.")
            }
        }
        .navigationTitle("Insights")
    }
}
