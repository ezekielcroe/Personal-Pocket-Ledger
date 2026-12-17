//
//  AccountsGuideView.swift
//  Pocket Ledger
//
//  Guide: the four account types.
//

import SwiftUI

// MARK: - 2. Account Types

struct AccountsGuideView: View {
    var body: some View {
        List {
            Section(footer: Text("Each type has its own rules, so the way money can move matches what the account is for.")) {
                AccountTypeGuideRow(
                    type: .debit, title: "Debit: Money You Spend",
                    description: "Checking accounts and cash. Money moves in and out freely. The balance turns red with Overdrawn if you record more than it holds."
                )
                AccountTypeGuideRow(
                    type: .goal, title: "Goal: Money You're Saving",
                    description: "Savings with a target. You can't spend from a Goal; transfer money to a Debit account first. At the target it shows Goal Reached, and you can unlock it as a Debit account."
                )
                AccountTypeGuideRow(
                    type: .limit, title: "Limit: Credit You Can Use",
                    description: "Credit cards, shown as the credit you have left. Purchases use it up and paying the bill restores it. If you go over, you can convert it to a Debt account to stop further spending."
                )
                AccountTypeGuideRow(
                    type: .debt, title: "Debt: Money You Owe",
                    description: "Loans and personal debts. You can only pay into it, never spend from it. At zero it shows Paid Off; archive it then."
                )
            }
        }
        .navigationTitle("Account Types")
    }
}
