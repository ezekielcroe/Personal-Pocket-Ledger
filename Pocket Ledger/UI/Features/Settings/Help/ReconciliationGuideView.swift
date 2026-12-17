//
//  ReconciliationGuideView.swift
//  Pocket Ledger
//
//  Guide: checking balances against the bank.
//

import SwiftUI

// MARK: - 4. Reconciliation

struct ReconciliationGuideView: View {
    var body: some View {
        List {
            Section(header: Text("How Fresh Each Balance Is")) {
                freshnessRow(.fresh, "Checked in the last 7 days.")
                freshnessRow(.stale, "Checked within 30 days.")
                freshnessRow(.overdue, "Not checked for over 30 days.")
            }

            Section(header: Text("How to Reconcile"),
                    footer: Text("A plug is a small Reconciliation Adjustment transaction. Insights leaves plugs out, unless you file one under your own category.")) {
                GuideDetailRow(icon: "1.circle.fill", color: .accentColor,
                               title: "Open Reconcile",
                               description: "At the bottom of the Accounts tab. The most overdue accounts come first.")
                GuideDetailRow(icon: "2.circle.fill", color: .accentColor,
                               title: "Enter Your Bank's Balance",
                               description: "If it matches, the account is marked Checked.")
                GuideDetailRow(icon: "3.circle.fill", color: .accentColor,
                               title: "Plug Any Gap",
                               description: "If it's $1.50 off, don't hunt for it. Tap Plug the Gap to record the difference.")
            }
        }
        .navigationTitle("Reconciliation")
    }

    private func freshnessRow(_ freshness: ReconciliationFreshness, _ description: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: freshness.symbol)
                .foregroundStyle(freshness.color)
            VStack(alignment: .leading, spacing: 2) {
                Text(freshness.shortLabel).font(.subheadline).fontWeight(.semibold)
                Text(description).font(.subheadline).foregroundColor(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
