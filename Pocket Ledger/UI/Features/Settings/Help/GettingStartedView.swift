//
//  GettingStartedView.swift
//  Pocket Ledger
//
//  Guide: first steps.
//

import SwiftUI

// MARK: - 0. Getting Started

struct GettingStartedView: View {
    var body: some View {
        List {
            Section(header: Text("1. Add Your Accounts"),
                    footer: Text("One account here for each one you have, starting from the balance your bank shows today.")) {
                AccountTypeGuideRow(type: .debit, title: "Debit",
                                    description: "Everyday money: checking accounts and cash.")
                AccountTypeGuideRow(type: .goal, title: "Goal",
                                    description: "Savings for something specific, with a target amount.")
                AccountTypeGuideRow(type: .limit, title: "Limit",
                                    description: "Credit cards. Set the target to your credit limit.")
                AccountTypeGuideRow(type: .debt, title: "Debt",
                                    description: "Loans and money you owe. Start from what you owe today.")
            }

            Section(header: Text("2. Keep Categories Broad")) {
                GuideDetailRow(
                    icon: "folder.fill", color: .accentColor,
                    title: "Five to Eight Is Plenty",
                    description: "Food, Housing, Transport, Income. Put shop names in Who instead. Manage them in More → Categories."
                )
            }

            Section(header: Text("3. Record a Transaction")) {
                GuideDetailRow(
                    icon: "plus.circle.fill", color: .accentColor,
                    title: "Open the Add Tab",
                    description: "Pick Inflow, Outflow or Transfer, then tap the account. The form opens with both set: type the amount and choose a category."
                )
                GuideDetailRow(
                    icon: "checkmark.circle.fill", color: .accentColor,
                    title: "Save",
                    description: "The balance updates straight away. If Save is greyed out, the line above it says what's missing."
                )
            }

            Section(header: Text("4. Make It a Habit")) {
                GuideDetailRow(
                    icon: "bell.fill", color: .accentColor,
                    title: "Templates for Repeats",
                    description: "Rent, salary and subscriptions can be templates, with an optional reminder. Each one sits under its account in the Add tab."
                )
                GuideDetailRow(
                    icon: "checkmark.seal.fill", color: .accentColor,
                    title: "Reconcile Weekly",
                    description: "Compare balances with your bank and plug any small gap."
                )
            }

            Section(header: Text("Later, When You Want Them")) {
                Text("Account groups, Who and Tags, Insights, and separate books for business.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .padding(.vertical, 2)
            }
        }
        .navigationTitle("Getting Started")
    }
}
