//
//  AddTransactionView+Rules.swift
//  Pocket Ledger
//
//  Add Transaction: which accounts and categories each type allows,
//  and why Save is unavailable.
//

import SwiftUI

extension AddTransactionView {

    // MARK: - Account Filtering

    /// Accounts available for selection as transaction source.
    var accountsForSourceSelection: [Account] {
        let activeAccounts = accountStore.accounts.filter { !$0.isArchived }

        switch type {
        case .inflow:
            // Money can flow INTO any account
            return activeAccounts

        case .outflow:
            // STRICT LOCK:
            // 1. Cannot spend directly from Debt (existing rule)
            // 2. Cannot spend directly from Goal (new rule)
            return activeAccounts.filter {
                $0.accountType != .debt &&
                $0.accountType != .goal
            }

        case .transfer:
            // EMERGENCY ACCESS:
            // Allow transfers FROM Goal accounts to other accounts.
            // Still prevent transfers FROM pure Debt accounts (like mortgages).
            return activeAccounts.filter { $0.accountType != .debt }
        }
    }

    // MARK: - Helpers

    var amountColor: Color {
        switch type {
        case .inflow: return .green
        case .outflow: return .primary
        case .transfer: return .blue
        }
    }

    var navTitle: String {
        if let _ = editingTransaction { return "Edit Transaction" }
        return type == .transfer ? "New Transfer" : "New Transaction"
    }

    /// True while nothing has been typed, so swiping the sheet away loses
    /// nothing. Edits and duplicates always count as having input.
    var isPristine: Bool {
        guard editingTransaction == nil, duplicatingTransaction == nil else { return false }
        let initialRemark = (template?.remark ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return amountString.trimmingCharacters(in: .whitespaces).isEmpty &&
            remark.trimmingCharacters(in: .whitespacesAndNewlines) == initialRemark
    }

    // MARK: - Selection Validity

    /// The source account is allowed for the current type (e.g. no outflows
    /// from Goal or Debt accounts, no transfers out of Debt). Nil counts as
    /// valid here; "nothing selected" is handled separately.
    var isSourceAccountValid: Bool {
        guard let id = accountID else { return true }
        return accountsForSourceSelection.contains { $0.id == id }
    }

    /// The transfer target is active and isn't the source account.
    var isTransferTargetValid: Bool {
        guard type == .transfer, let id = transferTargetAccountID else { return true }
        return id != accountID &&
            accountStore.accounts.contains { $0.id == id && !$0.isArchived }
    }

    /// The category matches the current type and isn't archived.
    /// Transfers don't use a category, so any value is fine there.
    var isCategoryValid: Bool {
        guard type != .transfer, let id = categoryID else { return true }
        return filteredCategories.contains { $0.id == id && !$0.isArchived }
    }

    /// Clears any selection the current type doesn't allow, so the form
    /// shows "Select" instead of quietly saving an invalid combination.
    func clearInvalidSelections() {
        if !isSourceAccountValid { accountID = nil }
        if !isTransferTargetValid { transferTargetAccountID = nil }
        if !isCategoryValid { categoryID = nil }
    }
}
