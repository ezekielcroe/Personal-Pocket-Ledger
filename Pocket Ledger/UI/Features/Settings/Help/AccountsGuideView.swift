//
//  AccountsGuideView.swift
//  Pocket Ledger
//
//  Guide: the four account types.
//

import SwiftUI

// MARK: - 2. Four Pillars

struct AccountsGuideView: View {
    var body: some View {
        List {
            Section {
                Text("Your accounts are not just buckets for money — they are behavioural contracts. Pocket Ledger divides the financial world into four distinct account types, each with its own rules of engagement.")
                    .font(.body)
                    .foregroundColor(.secondary)
                    .padding(.vertical, 4)
            }
            
            Section(header: Label { Text("Debit — The Liquid Hub") } icon: { AccountTypeIcon(type: .debit, size: 20) }) {
                GuideDetailRow(icon: "banknote", color: .accentColor,
                               title: "Concept: Now Money",
                               description: "Checking accounts, savings accounts used for spending, and physical cash. Money flows freely in and out.")
                GuideDetailRow(icon: "arrow.triangle.2.circlepath", color: .accentColor,
                               title: "Behaviour",
                               description: "Use this for daily operational spending. Record inflows when you get paid, outflows when you spend, and transfers when you move money to savings.")
                GuideDetailRow(icon: "exclamationmark.circle", color: .problem,
                               title: "Watch For",
                               description: "A balance that drops below zero. The app shows the balance in red — it means you've recorded more spending than you have available.")
            }
            
            Section(header: Label { Text("Goal — The Vault") } icon: { AccountTypeIcon(type: .goal, size: 20) }) {
                GuideDetailRow(icon: "target", color: .accentColor,
                               title: "Concept: Future Money",
                               description: "Savings earmarked for a specific purpose. A holiday fund, an emergency buffer, a new laptop. Set a Target Amount so the app can show your progress.")
                GuideDetailRow(icon: "lock.fill", color: .accentColor,
                               title: "The Lock Protocol",
                               description: "You cannot record outflows from a Goal account. It's locked to prevent savings from silently leaking into daily spending. To use the money, you first transfer it to a Debit account.")
                GuideDetailRow(icon: "key.fill", color: .accentColor,
                               title: "Maturity",
                               description: "When your balance reaches the Target Amount, the account shows a Maturity badge. You can then convert it to Debit, unlocking the funds for the purchase you saved for.")
            }
            
            Section(header: Label { Text("Limit — The Capacity Tank") } icon: { AccountTypeIcon(type: .limit, size: 20) }) {
                GuideDetailRow(icon: "creditcard.fill", color: .accentColor,
                               title: "Concept: Credit as a Finite Resource",
                               description: "Credit cards don't show a debt balance here — they show available capacity. A $2,000 limit account starts full. Each purchase depletes it. Paying the bill refills it.")
                GuideDetailRow(icon: "battery.100", color: .accentColor,
                               title: "Why This Framing Matters",
                               description: "Seeing 'I have $1,200 left on my card' is psychologically different from 'I owe $800'. The tank framing makes limits feel real and finite, not abstract.")
                GuideDetailRow(icon: "bolt.slash.fill", color: .problem,
                               title: "The Circuit Breaker",
                               description: "If spending exceeds your limit, you can freeze the account into a Debt account. This blocks all further outflows until you pay down the balance.")
            }
            
            Section(header: Label { Text("Debt — The Sink") } icon: { AccountTypeIcon(type: .debt, size: 20) }) {
                GuideDetailRow(icon: "exclamationmark.circle.fill", color: .caution,
                               title: "Concept: The Liability to Destroy",
                               description: "Loans, personal debts, anything you owe to someone else. The balance represents what you still owe — your goal is to reduce it to zero.")
                GuideDetailRow(icon: "arrow.down.to.line", color: .accentColor,
                               title: "Rule",
                               description: "You cannot spend from a Debt account. You can only transfer money into it. Each transfer is a visible victory — the balance shrinks, the obligation diminishes.")
                GuideDetailRow(icon: "checkmark.circle.fill", color: .accentColor,
                               title: "Zero Is the Win Condition",
                               description: "When a Debt account reaches zero, you've eliminated that liability. Archive it and move on.")
            }
        }
        .navigationTitle("Four Pillars")
    }
}
