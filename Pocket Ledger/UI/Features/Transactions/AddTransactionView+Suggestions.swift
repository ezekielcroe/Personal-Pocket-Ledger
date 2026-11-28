//
//  AddTransactionView+Suggestions.swift
//  Pocket Ledger
//
//  Add Transaction: remark suggestions, "Last time", and the
//  pre-selected account.
//

import SwiftUI

extension AddTransactionView {

    // MARK: - Remark Autocomplete

    var currentRemarkFragment: String {
        RemarkIndex.currentFragment(of: remark)
    }

    func refreshRemarkSuggestions() {
        remarkSuggestionList = transactionStore.remarkSuggestions(
            for: remark,
            type: type,
            categoryID: type == .transfer ? nil : categoryID
        )
    }

    /// The suggestion Return/Tab may accept (see `canAutoAccept`): never a
    /// "contains" match, never on an empty word, never over a finished word.
    var acceptableSuggestion: RemarkSuggestion? {
        guard !currentRemarkFragment.isEmpty else { return nil }
        return remarkSuggestionList.first(where: \.canAutoAccept)
    }

    func handleRemarkSubmit() {
        if let top = acceptableSuggestion {
            applyRemarkSuggestion(top)
        } else {
            remark = remark.trimmingCharacters(in: .whitespaces)
            focusedField = nil
        }
    }

    /// A phrase replaces the remark; a word completes the word being typed.
    /// Either way a space is appended so typing can continue, and focus is
    /// re-asserted because Return resigns it before this runs. The trailing
    /// space is trimmed on save.
    func applyRemarkSuggestion(_ suggestion: RemarkSuggestion) {
        switch suggestion.kind {
        case .phrase:
            remark = suggestion.text + " "
        case .word:
            remark = RemarkIndex.textBeforeFragment(of: remark) + suggestion.text + " "
        }
        DispatchQueue.main.async {
            focusedField = .remark
        }
    }

    // MARK: - "Last Time"

    /// The previous transaction with exactly this remark and type, if any.
    /// Offered, never applied automatically: the user taps to accept.
    var lastTimeMatch: Transaction? {
        guard editingTransaction == nil, type != .transfer else { return nil }
        return transactionStore.lastTransaction(withRemark: remark, type: type)
    }

    @ViewBuilder
    var lastTimeHint: some View {
        if let last = lastTimeMatch {
            let offerAccount = last.accountID != accountID && isAllowedSource(last.accountID)
            let offerCategory = last.categoryID != categoryID && isAllowedCategory(last.categoryID)
            let offerAmount = amountString.trimmingCharacters(in: .whitespaces).isEmpty

            if offerAccount || offerCategory || offerAmount {
                VStack(alignment: .leading, spacing: 8) {
                    Label {
                        Text(lastTimeSummary(for: last))
                    } icon: {
                        Image(systemName: "clock")
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)

                    HStack(spacing: 8) {
                        if offerAccount || offerCategory {
                            Button(lastTimeApplyLabel(account: offerAccount, category: offerCategory)) {
                                if offerAccount { accountID = last.accountID }
                                if offerCategory { categoryID = last.categoryID }
                                Haptics.selectionChanged()
                            }
                        }
                        if offerAmount {
                            Button("Use \(last.amount.formattedCurrency(symbol: currencySymbol))") {
                                amountString = Self.plainAmount(last.amount)
                                Haptics.selectionChanged()
                            }
                        }
                    }
                    // Bordered styles keep each button separately tappable
                    // inside a Form row.
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(.vertical, 2)
            }
        }
    }

    func lastTimeSummary(for last: Transaction) -> String {
        var parts: [String] = []
        if let category = transactionStore.categories.first(where: { $0.id == last.categoryID }) {
            parts.append(category.emoji.isEmpty ? category.name : "\(category.emoji) \(category.name)")
        }
        if let name = accountName(for: last.accountID) {
            parts.append(name)
        }
        parts.append(last.amount.formattedCurrency(symbol: currencySymbol))
        parts.append(last.date.formatted(.dateTime.day().month(.abbreviated)))
        return "Last time: " + parts.joined(separator: " · ")
    }

    func lastTimeApplyLabel(account: Bool, category: Bool) -> String {
        switch (account, category) {
        case (true, true):  return "Use same category & account"
        case (false, true): return "Use same category"
        default:            return "Use same account"
        }
    }

    func isAllowedSource(_ id: UUID) -> Bool {
        accountsForSourceSelection.contains { $0.id == id }
    }

    func isAllowedCategory(_ id: UUID) -> Bool {
        filteredCategories.contains { $0.id == id && !$0.isArchived }
    }

    // MARK: - Default Account

    /// Pre-selects the account used by the last transaction of this type,
    /// if it's allowed for the type. Only fills an empty field.
    func applyDefaultAccountIfNeeded() {
        guard editingTransaction == nil, accountID == nil,
              let id = transactionStore.lastUsedSourceAccountID(for: type),
              isAllowedSource(id) else { return }
        accountID = id
        if type == .transfer, transferTargetAccountID == id {
            transferTargetAccountID = nil
        }
    }
}
