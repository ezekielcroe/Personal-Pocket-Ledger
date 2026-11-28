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
            Section {
                Text("Since Pocket Ledger is offline-first, it relies on you to tell the truth. Reconciliation is the act of verifying that the app's truth matches reality — your actual bank balance.")
                    .font(.body)
                    .foregroundColor(.secondary)
                    .padding(.vertical, 4)
            }
            
            Section(header: Text("How Fresh Each Balance Is")) {
                HStack(spacing: 12) {
                    Image(systemName: ReconciliationFreshness.fresh.symbol)
                        .foregroundStyle(ReconciliationFreshness.fresh.color)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ReconciliationFreshness.fresh.shortLabel).font(.subheadline).fontWeight(.semibold)
                        Text("Checked against your bank in the last 7 days. Trusted.")
                            .font(.subheadline).foregroundColor(.secondary)
                    }
                }
                HStack(spacing: 12) {
                    Image(systemName: ReconciliationFreshness.stale.symbol)
                        .foregroundStyle(ReconciliationFreshness.stale.color)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ReconciliationFreshness.stale.shortLabel).font(.subheadline).fontWeight(.semibold)
                        Text("Checked within 30 days. Getting stale.")
                            .font(.subheadline).foregroundColor(.secondary)
                    }
                }
                HStack(spacing: 12) {
                    Image(systemName: ReconciliationFreshness.overdue.symbol)
                        .foregroundStyle(ReconciliationFreshness.overdue.color)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ReconciliationFreshness.overdue.shortLabel).font(.subheadline).fontWeight(.semibold)
                        Text("More than 30 days since the last check. Needs attention.")
                            .font(.subheadline).foregroundColor(.secondary)
                    }
                }
            }
            
            Section(header: Text("How to Reconcile")) {
                GuideDetailRow(icon: "1.circle.fill", color: .accentColor,
                               title: "Open Your Bank App",
                               description: "Find the current balance for the account you want to verify.")
                GuideDetailRow(icon: "2.circle.fill", color: .accentColor,
                               title: "Open Reconcile in Pocket Ledger",
                               description: "Tap Reconcile at the bottom of the Accounts tab. Every account is listed, most overdue first — fill in the ones you're checking.")
                GuideDetailRow(icon: "3.circle.fill", color: .accentColor,
                               title: "Enter the Real Balance",
                               description: "Type in what your bank shows. The app compares it to its own records.")
                GuideDetailRow(icon: "checkmark.circle.fill", color: .accentColor,
                               title: "Confirm",
                               description: "If they match, the account is marked Checked. If they don't, Pocket Ledger calculates the difference and offers to plug the gap automatically.")
            }
            
            Section(header: Text("The Reconcile Feature")) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("If your app shows $500 but your bank shows $498.50, don't spend an hour hunting for the $1.50 discrepancy.")
                        .font(.body)
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "wrench.and.screwdriver.fill").foregroundStyle(.tint)
                        Text("The Reconcile tool will calculate the $1.50 difference and automatically add a small 'Reconciliation Adjustment' transaction to close the gap. Insights leaves these adjustments out, so a plug never shows up as income or spending. If you file a plug under one of your own categories instead, it counts like any other transaction.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    Text("Perfection is the enemy of consistency.")
                        .font(.subheadline)
                        .italic()
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 4)
            }
        }
        .navigationTitle("Reconciliation")
    }
}
