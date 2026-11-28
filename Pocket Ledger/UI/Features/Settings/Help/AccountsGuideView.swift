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
            
            Section(header: Text("🟢 Debit — The Liquid Hub")) {
                GuideDetailRow(icon: "banknote", color: .green,
                               title: "Concept: Now Money",
                               description: "Checking accounts, savings accounts used for spending, and physical cash. Money flows freely in and out.")
                GuideDetailRow(icon: "arrow.triangle.2.circlepath", color: .green,
                               title: "Behaviour",
                               description: "Use this for daily operational spending. Record inflows when you get paid, outflows when you spend, and transfers when you move money to savings.")
                GuideDetailRow(icon: "exclamationmark.circle", color: .red,
                               title: "Watch for",
                               description: "A balance that drops below zero. The app highlights this in red — it means you've recorded more spending than you have available.")
            }
            
            Section(header: Text("🔵 Goal — The Vault")) {
                GuideDetailRow(icon: "target", color: .blue,
                               title: "Concept: Future Money",
                               description: "Savings earmarked for a specific purpose. A holiday fund, an emergency buffer, a new laptop. Set a Target Amount so the app can show your progress.")
                GuideDetailRow(icon: "lock.fill", color: .blue,
                               title: "The Lock Protocol",
                               description: "You cannot record outflows from a Goal account. It's locked to prevent savings from silently leaking into daily spending. To use the money, you first transfer it to a Debit account.")
                GuideDetailRow(icon: "key.fill", color: .blue,
                               title: "Maturity",
                               description: "When your balance reaches the Target Amount, the account shows a Maturity badge. You can then convert it to Debit, unlocking the funds for the purchase you saved for.")
            }
            
            Section(header: Text("🟣 Limit — The Capacity Tank")) {
                GuideDetailRow(icon: "creditcard.fill", color: .purple,
                               title: "Concept: Credit as a Finite Resource",
                               description: "Credit cards don't show a debt balance here — they show available capacity. A $2,000 limit account starts full. Each purchase depletes it. Paying the bill refills it.")
                GuideDetailRow(icon: "battery.100", color: .purple,
                               title: "Why this framing matters",
                               description: "Seeing 'I have $1,200 left on my card' is psychologically different from 'I owe $800'. The tank framing makes limits feel real and finite, not abstract.")
                GuideDetailRow(icon: "bolt.slash.fill", color: .red,
                               title: "The Circuit Breaker",
                               description: "If spending exceeds your limit, you can freeze the account into a Debt account. This blocks all further outflows until you pay down the balance.")
            }
            
            Section(header: Text("🟠 Debt — The Sink")) {
                GuideDetailRow(icon: "exclamationmark.triangle.fill", color: .orange,
                               title: "Concept: The Liability to Destroy",
                               description: "Loans, personal debts, anything you owe to someone else. The balance represents what you still owe — your goal is to reduce it to zero.")
                GuideDetailRow(icon: "arrow.down.to.line", color: .orange,
                               title: "Rule",
                               description: "You cannot spend from a Debt account. You can only transfer money into it. Each transfer is a visible victory — the balance shrinks, the obligation diminishes.")
                GuideDetailRow(icon: "checkmark.circle.fill", color: .green,
                               title: "Zero is the win condition",
                               description: "When a Debt account reaches zero, you've eliminated that liability. Archive it and move on.")
            }
        }
        .navigationTitle("Four Pillars")
    }
}
