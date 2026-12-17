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

    var navTitle: String {
        if let _ = editingTransaction { return "Edit Transaction" }
        return type == .transfer ? "New Transfer" : "New Transaction"
    }

    /// True while nothing has been typed, so swiping the sheet away loses
    /// nothing. Edits and duplicates always count as having input.
    var isPristine: Bool {
        guard editingTransaction == nil, duplicatingTransaction == nil, !movesToGoal else { return false }
        let initialRemark = (template?.remark ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return amountString.trimmingCharacters(in: .whitespaces).isEmpty &&
            remark.trimmingCharacters(in: .whitespacesAndNewlines) == initialRemark &&
            DetailFields.list(from: whoText) == (template?.who ?? []) &&
            DetailFields.clean(placeText) == (template?.place ?? "") &&
            DetailFields.list(from: tagsText) == (template?.tags ?? [])
    }

    /// Accounts the To side may use: every active account except the From
    /// one, or only Goals for "Move to a Goal".
    var transferTargets: [Account] {
        accountStore.accounts.filter {
            $0.id != accountID && !$0.isArchived && (!movesToGoal || $0.accountType == .goal)
        }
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

    // MARK: - Debt Payments

    /// The Debt account this entry pays into, if any: the account of an
    /// inflow, or the To account of a transfer.
    var debtAccountBeingPaid: Account? {
        let id: UUID?
        switch type {
        case .inflow:   id = accountID
        case .transfer: id = transferTargetAccountID
        case .outflow:  id = nil
        }
        guard let id, let account = accountStore.accounts.first(where: { $0.id == id }),
              account.accountType == .debt else { return nil }
        return account
    }

    /// Why `amount` can't be paid into the selected Debt account: a Debt
    /// account never goes below zero. Nil when the payment fits.
    func debtOverpaymentReason(for amount: Decimal) -> String? {
        guard let debt = debtAccountBeingPaid else { return nil }
        var editedIDs: Set<UUID> = []
        if let editing = editingTransaction {
            editedIDs.insert(editing.id)
            if let linked = editing.linkedTransactionID { editedIDs.insert(linked) }
        }
        guard let owed = FinancialCalculator.maxPayment(into: debt, in: transactionStore.transactions,
                                                        excluding: editedIDs),
              amount > owed else { return nil }
        if owed == 0 { return "\(debt.name) is already paid off" }
        return "Only \(owed.formattedCurrency(symbol: currencySymbol)) is left to pay on \(debt.name)"
    }

    /// Clears any selection the current type doesn't allow, so the form
    /// shows "Select" instead of quietly saving an invalid combination.
    func clearInvalidSelections() {
        if !isSourceAccountValid { accountID = nil }
        if !isTransferTargetValid { transferTargetAccountID = nil }
        if !isCategoryValid { categoryID = nil }
    }
}
