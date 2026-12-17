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
                               description: "Transfers into Goals step down as solid blue. Money taken back out of a Goal sits right after Income as an outlined blue column marked +, since it added to what you had to use. Steps show + or − on their amounts.")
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
                               description: "Up to five things furthest from their usual amount. Each row says what you've spent and what's usual, with a bar and a marker for the usual amount, and whether more visits or bigger purchases caused it. Usual is the middle of your last six months or eight weeks at the same point. It appears once there are three periods to compare.")
                GuideDetailRow(icon: "speedometer", color: .secondary,
                               title: "Pace",
                               description: "While a period runs: spending so far against where past periods usually were by now, and the range it's likely to end in. The key under the chart gives both figures.")
                GuideDetailRow(icon: "chart.bar.fill", color: .secondary,
                               title: "Income and Spending",
                               description: "Income and spending side by side for recent periods. Tap a period to see what came in, went out and was left; tap it again to clear.")
                GuideDetailRow(icon: "calendar", color: .secondary,
                               title: "Spending by Day",
                               description: "Weeks and months only. Darker days had more spending; tap one to see its transactions.")
                GuideDetailRow(icon: "exclamationmark.circle.fill", color: .caution,
                               title: "Trust Card",
                               description: "Appears when an account hasn't been checked against your bank in 30 days, or when the period has plugs. Plugs are left out of every figure.")
            }

            Section(header: Text("Breakdowns")) {
                GuideDetailRow(icon: "folder.fill", color: .secondary,
                               title: "Category, Account, Group",
                               description: "Each dollar lands in exactly one row. The menu at the top of the card switches between spending and income.")
                GuideDetailRow(icon: "person.2", color: .secondary,
                               title: "Who, Place, Tag and Bucket",
                               description: "One transaction can appear in several rows, so these show totals without percentages. Search narrows the list. Older remarks are read as tags once they've been used twice.")
                GuideDetailRow(icon: "chart.xyaxis.line", color: .secondary,
                               title: "Item Detail",
                               description: "Tap a row for its own screen: 6, 12 or 24 periods, how often and how much, and any steady drift up or down. Tap a column to see its amount.")
                GuideDetailRow(icon: "repeat", color: .secondary,
                               title: "Bills & Subscriptions",
                               description: "Payments to the same Who at a steady rhythm and price, found from your history.")
            }

            Section(header: Text("Navigating")) {
                GuideDetailRow(icon: "chevron.left.circle", color: .secondary,
                               title: "Periods",
                               description: "The arrows step through weeks, months or years. Tap the date to return to now.")
                GuideDetailRow(icon: "line.3.horizontal.decrease.circle", color: .secondary,
                               title: "Filters and Saved Views",
                               description: "Hide accounts or categories, exclude outliers, or set amount limits, then save the combination as a view.")
                GuideDetailRow(icon: "slider.horizontal.3", color: .secondary,
                               title: "Edit Cards",
                               description: "Choose which cards appear, from the filter menu or the button at the end of the page. The order stays the same.")
            }
        }
        .navigationTitle("Insights")
    }
}
