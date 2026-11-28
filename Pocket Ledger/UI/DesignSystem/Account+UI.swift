//
//  Account+UI.swift
//  Pocket Ledger
//
//  How each account type looks, in one place so every screen agrees.
//

import SwiftUI

extension AccountType {

    /// SF Symbol icon for each account type
    var icon: String {
        switch self {
        case .debit:  return "banknote"
        case .goal:   return "lock.fill"
        case .limit:  return "creditcard.fill"
        case .debt:   return "minus.circle.fill"
        }
    }

    /// Section header name used for grouping in lists
    var sectionName: String {
        self.rawValue
    }

    /// "Debit Account", "Limit Account" and so on.
    var displayName: String {
        rawValue + " Account"
    }

    var color: Color {
        switch self {
        case .debit:  return .green
        case .goal:   return .blue
        case .limit:  return .purple
        case .debt:   return .orange
        }
    }
}

extension Account {
    /// Colour for this account's balance: red when a Debit account is
    /// overdrawn or a Limit is exceeded, green when a Goal is met or a Debt
    /// is paid off, orange while a Debt is owed, and `neutral` otherwise.
    func balanceColor(_ balance: Decimal, neutral: Color = .primary) -> Color {
        switch accountType {
        case .debit:
            return balance < 0 ? .red : neutral
        case .goal:
            if let target = targetAmount, balance >= target { return .green }
            return neutral
        case .limit:
            if let target = targetAmount, balance > target { return .red }
            return neutral
        case .debt:
            return balance > 0 ? .orange : .green
        }
    }
}

extension ReconciliationFreshness {
    var color: Color {
        switch self {
        case .fresh:   return .green
        case .stale:   return .yellow
        case .overdue: return .red
        }
    }
}
