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
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Let's start by setitng up a simple personal finance ecosystem.")
                        .font(.body)
                    Text("This guide walks you through setup so you're ready to track from day one.")
                        .font(.body)
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 4)
            }
            
            Section(header: Text("Step 1 — Set Up Your Accounts")) {
                GuideDetailRow(
                    icon: "1.circle.fill", color: .accentColor,
                    title: "Mirror Your Real-World Accounts",
                    description: "Start with what you actually have: a checking account, a savings account, and any credit cards. One account in real life = one account in the app."
                )
                GuideDetailRow(
                    icon: "banknote", color: .accentColor,
                    title: "Debit Accounts",
                    description: "Your checking account, cash wallet, or any account you spend freely from. Set the Initial Balance to what your bank shows right now."
                )
                GuideDetailRow(
                    icon: "creditcard.fill", color: .accentColor,
                    title: "Limit Accounts",
                    description: "Your credit cards. Set the Target Amount to your credit limit. The balance shows how much of that limit you've used."
                )
                GuideDetailRow(
                    icon: "target", color: .accentColor,
                    title: "Goal Accounts",
                    description: "Savings working toward something specific — a holiday, an emergency fund, a new laptop. Set a Target Amount and work to fill it up."
                )
                GuideDetailRow(
                    icon: "exclamationmark.circle.fill", color: .caution,
                    title: "Debt Accounts",
                    description: "Loans, personal debts, anything you owe. Set the Initial Balance to what you owe. Every repayment reduces it."
                )
            }
            
            Section(header: Text("Step 2 — Set Up Your Categories")) {
                GuideDetailRow(
                    icon: "folder.fill", color: .accentColor,
                    title: "Keep Them Broad",
                    description: "Categories describe the nature of the expense: Housing, Food, Transport, Income, Health. Aim for 5–8 total. You don't need one for every merchant."
                )
                GuideDetailRow(
                    icon: "plus.circle", color: .accentColor,
                    title: "Create Them from Settings",
                    description: "Go to Settings → Categories and create the ones that fit your life. You can add more at any time."
                )
            }
            
            Section(header: Text("Step 3 — Record Your First Transaction")) {
                GuideDetailRow(
                    icon: "plus.circle.fill", color: .accentColor,
                    title: "Tap Add Transaction",
                    description: "On the Transactions tab, tap Add Transaction at the bottom of the screen."
                )
                GuideDetailRow(
                    icon: "arrow.down.circle.fill", color: .accentColor,
                    title: "Choose a Type",
                    description: "At the top of the form. Inflow for money coming in (a salary, a refund). Outflow for money going out (a purchase, a bill). Transfer for moving money between your own accounts."
                )
                GuideDetailRow(
                    icon: "building.columns.fill", color: .accentColor,
                    title: "Pick an Account",
                    description: "Which of your accounts was involved? If you paid by credit card, select that Limit account. Next time, the account you last used for that type is already selected — check it, and change it if needed."
                )
                GuideDetailRow(
                    icon: "checkmark.circle.fill", color: .accentColor,
                    title: "Fill in the Rest and Save",
                    description: "Type the amount and tap Next. Your most-used categories appear as buttons — one tap picks one — with the full list behind More. Then add an optional remark and save; the balance updates immediately. If Save is greyed out, the line above it says what's missing."
                )
            }
            
            Section(header: Text("Step 4 — Build a Habit")) {
                GuideDetailRow(
                    icon: "bell.fill", color: .accentColor,
                    title: "Use Templates for Recurring Transactions",
                    description: "Rent, subscriptions, salary — anything that repeats. Create a Template once, and it pre-fills the form every time (except amount). You can attach a scheduled reminder so the app nudges you."
                )
                GuideDetailRow(
                    icon: "checkmark.seal.fill", color: .accentColor,
                    title: "Reconcile Weekly",
                    description: "Once a week, open your bank app and compare balances. Use the Reconcile tool if anything is off. A Checked mark beside an account means its balance matches your bank."
                )
                GuideDetailRow(
                    icon: "clock.arrow.circlepath", color: .secondary,
                    title: "Don't Aim for Perfection",
                    description: "If you miss a day, catch up. If a balance is slightly off, use the Reconcile plug. Consistency over time matters far more than precision on any single day."
                )
            }
            
            Section(header: Text("What to Ignore for Now")) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("You don't need to set up everything on day one. These features exist when you're ready for them:")
                        .font(.body)
                        .foregroundColor(.secondary)
                    bulletRow("Account Groups — for grouping related accounts together (e.g. all credit cards)")
                    bulletRow("Remarks — a free-text note for the payee or context (e.g. Starbucks, Anniversary dinner), plus optional #tags for why (#work)")
                    bulletRow("Insights & Buckets — spending charts, breakdowns, and remark groupings, more useful once you have a few weeks of data")
                    bulletRow("Multiple Books — for separating personal and business finances entirely")
                }
                .padding(.vertical, 4)
            }
        }
        .navigationTitle("Getting Started")
    }
    
    private func bulletRow(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("•")
                .foregroundColor(.secondary)
            Text(text)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
