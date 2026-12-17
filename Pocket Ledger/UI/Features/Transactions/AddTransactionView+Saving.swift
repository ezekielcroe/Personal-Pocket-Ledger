//
//  AddTransactionView+Saving.swift
//  Pocket Ledger
//
//  Add Transaction: moving through the form, saving, and the
//  "Saved" banner for batch entry.
//

import SwiftUI

extension AddTransactionView {

    // MARK: - Saved Banner

    @ViewBuilder
    var savedBannerView: some View {
        if let banner = savedBanner {
            Label(banner.text, systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color(.secondarySystemGroupedBackground), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.1)))
                .padding(.top, 6)
                .padding(.horizontal)
                .transition(.move(edge: .top).combined(with: .opacity))
                .allowsHitTesting(false)
        }
    }

    /// e.g. "Saved −$4.50 · Starbucks", or "Saved $50.00 · DBS → Amex".
    func savedSummary() -> String {
        let amount = MathParser.calculate(amountString).formattedCurrency(symbol: currencySymbol)
        let trimmedRemark = enteredPrimaryText
        switch type {
        case .transfer:
            let from = accountName(for: accountID) ?? "?"
            let to = accountName(for: transferTargetAccountID) ?? "?"
            return "Saved \(amount) · \(from) → \(to)"
        case .inflow, .outflow:
            let sign = type == .inflow ? "+" : "−"
            let detail = trimmedRemark.isEmpty ? (categoryName(for: categoryID) ?? "") : trimmedRemark
            return detail.isEmpty ? "Saved \(sign)\(amount)" : "Saved \(sign)\(amount) · \(detail)"
        }
    }

    func showSavedBanner(_ summary: String) {
        let text = sessionSavedCount > 1 ? "\(summary) (\(sessionSavedCount) saved)" : summary
        let banner = SavedBanner(text: text)
        withMotion(.easeOut(duration: Motion.large)) { savedBanner = banner }
        UIAccessibility.post(notification: .announcement, argument: text)
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.5))
            if savedBanner?.id == banner.id {
                withMotion(Motion.exit) { savedBanner = nil }
            }
        }
    }

    // MARK: - Logic

    /// Who, else the Note: what a row or banner names the entry by.
    var enteredPrimaryText: String {
        let who = DetailFields.list(from: whoText)
        return who.isEmpty ? remark.trimmingCharacters(in: .whitespacesAndNewlines) : DetailFields.text(of: who)
    }

    /// A starting name for a new template, so the name field is never
    /// blank: Who or the Note, else the category, else the type.
    var suggestedTemplateName: String {
        let trimmedRemark = enteredPrimaryText
        if !trimmedRemark.isEmpty { return trimmedRemark }
        if type != .transfer, let category = categoryName(for: categoryID) { return category }
        return type.rawValue.capitalized
    }

    func saveTemplate() {
        guard let accountID else { return }
        let typed = templateName.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = typed.isEmpty ? suggestedTemplateName : typed

        transactionStore.addTemplate(
            name: name,
            type: type,
            accountID: accountID,
            categoryID: categoryID,
            isOutlier: isOutlier,
            transferTargetAccountID: type == .transfer ? transferTargetAccountID : nil,
            remark: remark.trimmingCharacters(in: .whitespacesAndNewlines),
            who: DetailFields.list(from: whoText),
            place: DetailFields.clean(placeText),
            tags: DetailFields.list(from: tagsText)
        )
    }

    /// Categories offered for the current type. System categories (Transfer,
    /// Reconciliation Adjustment) are managed by the app and never offered.
    var filteredCategories: [Category] {
        transactionStore.categories.filter {
            $0.type.rawValue == type.rawValue && !$0.isSystemCategory
        }
    }

    /// The transaction's category still exists and matches its type. The
    /// app's own categories (such as a reconciliation plug) always count.
    func hasUsableCategory(_ transaction: Transaction) -> Bool {
        guard let category = transactionStore.categories.first(where: { $0.id == transaction.categoryID }) else {
            return false
        }
        return category.isSystemCategory || category.type.rawValue == transaction.type.rawValue
    }

    func accountName(for id: UUID?) -> String? {
        guard let id = id else { return nil }
        return accountStore.accounts.first(where: { $0.id == id })?.name
    }

    func categoryName(for id: UUID?) -> String? {
        guard let id = id else { return nil }
        return transactionStore.categories.first(where: { $0.id == id })?.name
    }

    var canSave: Bool { saveBlockedReason == nil }

    /// Why Save is unavailable, in plain words; nil when the form can save.
    var saveBlockedReason: String? {
        let trimmedAmount = amountString.trimmingCharacters(in: .whitespaces)
        if trimmedAmount.isEmpty { return "Enter an amount" }
        guard let amount = MathParser.evaluate(trimmedAmount) else {
            return "The amount isn't a valid calculation"
        }
        if amount <= 0 { return "The amount must be more than zero" }

        if type == .transfer {
            guard accountID != nil else { return "Choose a From account" }
            guard let target = transferTargetAccountID else { return "Choose a To account" }
            if target == accountID { return "From and To must be different accounts" }
        } else {
            guard accountID != nil else { return "Choose an account" }
            guard categoryID != nil else { return "Choose a category" }
        }

        // New transactions must respect the account rules for their type.
        // Edits are exempt: the type can't change while editing, and an
        // existing record may legitimately sit on a since-archived account.
        if editingTransaction == nil {
            if !isSourceAccountValid { return sourceAccountRule }
            if !isTransferTargetValid { return "Choose a different To account" }
            if !isCategoryValid {
                return type == .inflow ? "Choose an income category" : "Choose a spending category"
            }
        }
        // Applies to edits too, so an old overpayment has to be corrected
        // before it can be saved again.
        if let reason = debtOverpaymentReason(for: amount) { return reason }
        return nil
    }

    /// Explains why the selected source account isn't allowed.
    var sourceAccountRule: String {
        if let id = accountID, accountStore.accounts.first(where: { $0.id == id })?.isArchived == true {
            return "That account is archived"
        }
        switch type {
        case .outflow:  return "Spending can't come from a Goal or Debt account"
        case .transfer: return "Transfers can't start from a Debt account"
        case .inflow:   return "Choose an active account"
        }
    }

    // MARK: - Step-by-step Flow

    enum NavigationStep {
        case account
        case secondary
    }

    /// Opens whichever required choice is still missing. Once everything is
    /// chosen, goes straight to the first detail field (e.g. on the second
    /// "Save &" entry, where account and category carry over).
    func checkAndPresentNextField(startingFrom step: NavigationStep) {
        switch step {
        case .account:
            if accountID == nil {
                showAccountPicker = true
                return
            }
            fallthrough

        case .secondary:
            if type == .transfer {
                if transferTargetAccountID == nil {
                    showTransferTargetPicker = true
                    return
                }
            } else if categoryID == nil {
                // Chips put the common categories one tap away on the form
                // itself; only open the full list when there are none.
                if categoryChips.isEmpty {
                    showCategoryPicker = true
                }
                return
            }
            focusedField = visibleDetailFields.first
        }
    }

    func advanceAfterAccountSelection() {
        guard accountID != nil else { return }
        accountIsDefault = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            checkAndPresentNextField(startingFrom: .secondary)
        }
    }

    /// After the transfer target is chosen, hand focus to the first empty
    /// detail field so typing can start immediately. The delay lets the
    /// sheet finish dismissing before the keyboard comes up.
    func advanceAfterTransferTargetSelection() {
        guard transferTargetAccountID != nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            focusedField = firstEmptyDetailField
        }
    }

    /// After a category is chosen, hand focus to the first empty detail
    /// field so typing can start immediately.
    func advanceAfterCategorySelection() {
        guard categoryID != nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            focusedField = firstEmptyDetailField
        }
    }

    /// Saves, confirms with a banner, and resets for the next entry. Account,
    /// category, type and date carry over; amount, details and the one-off
    /// flag reset.
    func saveAndAddAnother() {
        let summary = savedSummary()
        saveTransaction(shouldDismiss: false)
        sessionSavedCount += 1
        showSavedBanner(summary)
        amountString = ""
        isOutlier = false
        remark = ""
        whoText = ""
        placeText = ""
        tagsText = ""
        focusedField = .amount
    }

    func saveTransaction(shouldDismiss: Bool = true) {
        let amount = MathParser.calculate(amountString)
        let trimmedRemark = remark.trimmingCharacters(in: .whitespacesAndNewlines)
        let who = DetailFields.list(from: whoText)
        let place = DetailFields.clean(placeText)
        let tags = DetailFields.list(from: tagsText)

        if type == .transfer {
            guard let fromAcc = accountID, let toAcc = transferTargetAccountID else { return }
            if let existing = editingTransaction, existing.linkedTransactionID != nil {
                transactionStore.updateTransfer(existing, from: fromAcc, to: toAcc, amount: amount,
                                                date: date, isOutlier: isOutlier, remark: trimmedRemark,
                                                who: who, place: place, tags: tags)
            } else {
                transactionStore.addTransfer(from: fromAcc, to: toAcc, amount: amount, date: date,
                                             isOutlier: isOutlier, remark: trimmedRemark,
                                             who: who, place: place, tags: tags)
            }
        } else {
            guard let accountID = accountID, let categoryID = categoryID else { return }
            
            if let existing = editingTransaction {
                var updated = existing
                updated.type = type
                updated.accountID = accountID
                updated.categoryID = categoryID
                updated.amount = amount
                updated.date = date
                updated.isOutlier = isOutlier
                updated.remark = trimmedRemark
                updated.who = who
                updated.place = place
                updated.tags = tags
                transactionStore.updateTransaction(updated)
            } else {
                transactionStore.addTransaction(
                    type: type,
                    accountID: accountID,
                    categoryID: categoryID,
                    amount: amount,
                    date: date,
                    isOutlier: isOutlier,
                    remark: trimmedRemark,
                    who: who,
                    place: place,
                    tags: tags
                )
            }
        }
        Haptics.notify(.success)
        if shouldDismiss {
            dismiss()
        }
    }
}
