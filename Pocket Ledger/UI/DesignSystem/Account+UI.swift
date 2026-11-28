//
//  Account+UI.swift
//  Pocket Ledger
//
//  How each account type looks, in one place so every screen agrees.
//

import SwiftUI

extension AccountType {

    /// SF Symbol for each account type. Each type has its own shape, so
    /// the type reads even without its colour.
    var icon: String {
        switch self {
        case .debit:  return "banknote"
        case .goal:   return "lock.fill"
        case .limit:  return "creditcard.fill"
        case .debt:   return "doc.text.fill"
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

    /// Each type's colour: Debit green, Goal blue, Limit orange, Debt
    /// violet. Checked as neighbours in the Accounts list for colour-blind
    /// separation and contrast in light and dark; the symbol and section
    /// still carry the type for anyone who can't tell them apart. Goal
    /// matches Saved in Insights, and Limit matches Spent.
    var color: Color {
        switch self {
        case .debit: return Color(light: 0x2E7D4F, dark: 0x34965A)
        case .goal:  return Color(light: 0x2A78D6, dark: 0x3987E5)
        case .limit: return Color(light: 0xEB6834, dark: 0xD95926)
        case .debt:  return Color(light: 0x6250D6, dark: 0x9085E9)
        }
    }
}

extension AccountMilestone {
    var symbol: String {
        isGood ? "checkmark.seal.fill" : "exclamationmark.circle.fill"
    }

    var color: Color {
        isGood ? .confirmed : .problem
    }

    /// "Goal Reached", "Over Limit by $150.00" and so on.
    func label(currencySymbol: String) -> String {
        switch self {
        case .goalReached:      return "Goal Reached"
        case .paidOff:          return "Paid Off"
        case .overdrawn:        return "Overdrawn"
        case .overLimit(let by): return "Over Limit by \(by.formattedCurrency(symbol: currencySymbol))"
        }
    }
}

extension Account {
    /// Colour for this account's balance. Money is shown in the normal
    /// text colour (`neutral`); only a problem turns it red: a Debit account
    /// that is overdrawn, or a Limit that is over its limit. A met goal or a
    /// paid-off debt is shown by its status badge, not by colouring money.
    func balanceColor(_ balance: Decimal, neutral: Color = .primary) -> Color {
        switch accountType {
        case .debit:
            return balance < 0 ? .problem : neutral
        case .limit:
            if let target = targetAmount, balance > target { return .problem }
            return neutral
        case .goal, .debt:
            return neutral
        }
    }
}

extension ReconciliationFreshness {
    /// A shape for each state, so the meaning never rests on colour alone.
    var symbol: String {
        switch self {
        case .fresh:   return "checkmark.circle.fill"
        case .stale:   return "clock"
        case .overdue: return "exclamationmark.circle.fill"
        }
    }

    /// A few words for a list row.
    var shortLabel: String {
        switch self {
        case .fresh:   return "Checked"
        case .stale:   return "Check Soon"
        case .overdue: return "Check Due"
        }
    }

    var color: Color {
        switch self {
        case .fresh:   return .confirmed
        case .stale:   return .caution
        case .overdue: return .problem
        }
    }
}
