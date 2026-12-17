//
//  EntryChoices.swift
//  Pocket Ledger
//
//  What the Add tab offers: the accounts a type may start from, and the
//  templates that sit under each account. One place for these rules, so
//  the Add tab, the form and template editing can't disagree. Pure, so
//  it can be tested.
//

import Foundation

nonisolated enum EntryChoices {

    /// Accounts a new entry of `type` may start from, in the stored order.
    /// - Inflow: money can come into any account.
    /// - Outflow: never straight from a Goal or a Debt account.
    /// - Transfer: from anything but a Debt account (a Goal may be drawn
    ///   on in an emergency).
    static func sourceAccounts(for type: TransactionType, in accounts: [Account]) -> [Account] {
        accounts.filter { account in
            guard !account.isArchived else { return false }
            switch type {
            case .inflow:   return true
            case .outflow:  return account.accountType != .debt && account.accountType != .goal
            case .transfer: return account.accountType != .debt
            }
        }
    }

    /// Templates of `type` that start from `accountID`, by name.
    static func templates(_ templates: [TransactionTemplate], type: TransactionType,
                          accountID: UUID) -> [TransactionTemplate] {
        templates
            .filter { $0.type == type && $0.accountID == accountID }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Whether a template can sit under an account in the Add tab: it has
    /// an account, and that account still exists, is active and allows the
    /// template's type.
    static func hasUsableAccount(_ template: TransactionTemplate, accounts: [Account]) -> Bool {
        guard let id = template.accountID else { return false }
        return sourceAccounts(for: template.type, in: accounts).contains { $0.id == id }
    }

    /// Templates the Add tab can't place: saved before an account was
    /// required, or whose account was archived, deleted or changed type.
    static func templatesNeedingAccount(_ templates: [TransactionTemplate],
                                        accounts: [Account]) -> [TransactionTemplate] {
        templates
            .filter { !hasUsableAccount($0, accounts: accounts) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}
