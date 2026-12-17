//
//  AddTransactionView+Suggestions.swift
//  Pocket Ledger
//
//  Add Transaction: suggestions for the focused field, "Last time" by
//  payee, and the pre-selected account.
//

import SwiftUI

/// One chip in the keyboard bar.
struct FieldSuggestion: Hashable, Identifiable {
    let text: String
    /// Return/Tab may take it: a prefix match on something not already
    /// typed in full. "Contains" matches need a deliberate tap.
    let canAutoAccept: Bool
    /// For the Note: a whole past note replaces the text; a word completes
    /// the word being typed.
    var replacesAll = false

    var id: String { text.lowercased() + (replacesAll ? "|all" : "") }
}

extension AddTransactionView {

    // MARK: - List Fields

    /// The value being typed in Who or Tags: everything after the last comma.
    static func listFragment(_ text: String) -> String {
        guard let comma = text.lastIndex(of: ",") else { return text.trimmingCharacters(in: .whitespaces) }
        return text[text.index(after: comma)...].trimmingCharacters(in: .whitespaces)
    }

    /// Everything up to and including the last comma, with one space after.
    static func listStem(_ text: String) -> String {
        guard let comma = text.lastIndex(of: ",") else { return "" }
        return String(text[...comma]) + " "
    }

    // MARK: - Refresh

    func refreshSuggestions() {
        fieldSuggestions = suggestions(for: focusedField)
    }

    func suggestions(for field: Field?) -> [FieldSuggestion] {
        let category = type == .transfer ? nil : categoryID
        let index = transactionStore.detailIndex
        switch field {
        case .who, .tags:
            let detailField: DetailEntryField = field == .who ? .who : .tags
            let text = field == .who ? whoText : tagsText
            let fragment = Self.listFragment(text)
            let taken = Set(DetailFields.list(from: Self.listStem(text)).map(DetailFields.key))
            let known = index.isKnown(fragment, in: detailField)
            return index.suggestions(for: detailField, fragment: fragment, categoryID: category,
                                     excluding: taken, limit: 3)
                .map { value in
                    FieldSuggestion(text: value,
                                    canAutoAccept: !fragment.isEmpty && !known &&
                                        DetailFields.key(value).hasPrefix(DetailFields.key(fragment)))
                }
        case .place:
            let known = index.isKnown(placeText, in: .place)
            return index.suggestions(for: .place, fragment: placeText, categoryID: category, limit: 3)
                .map { value in
                    FieldSuggestion(text: value,
                                    canAutoAccept: !placeText.isEmpty && !known &&
                                        DetailFields.key(value).hasPrefix(DetailFields.key(placeText)))
                }
        case .note:
            return transactionStore.remarkSuggestions(for: remark, type: type, categoryID: category)
                .map { FieldSuggestion(text: $0.text, canAutoAccept: $0.canAutoAccept,
                                       replacesAll: $0.kind == .phrase) }
        case .amount, nil:
            return []
        }
    }

    /// Puts a suggestion into the focused field. List fields get ", " after
    /// the value so the next one can follow.
    func apply(_ suggestion: FieldSuggestion) {
        switch focusedField {
        case .who:
            whoText = Self.listStem(whoText) + suggestion.text + ", "
        case .tags:
            tagsText = Self.listStem(tagsText) + suggestion.text + ", "
        case .place:
            placeText = suggestion.text
        case .note:
            remark = suggestion.replacesAll
                ? suggestion.text + " "
                : RemarkIndex.textBeforeFragment(of: remark) + suggestion.text + " "
        case .amount, nil:
            break
        }
        Haptics.selectionChanged()
    }

    // MARK: - "Last Time"

    /// The previous transaction with this payee (the first Who) and type.
    /// Offered, never applied automatically: the user taps to accept.
    var lastTimeMatch: Transaction? {
        guard editingTransaction == nil, type != .transfer,
              let payee = DetailFields.list(from: whoText).first else { return nil }
        return transactionStore.detailIndex.lastTransaction(payee: payee, type: type)
    }

    /// What tapping "Last time" would fill: only what isn't set yet.
    var lastTimeOffer: (account: Bool, category: Bool, amount: Bool)? {
        guard let last = lastTimeMatch else { return nil }
        let account = (accountID == nil || accountIsDefault) && last.accountID != accountID
            && isAllowedSource(last.accountID)
        let category = categoryID == nil && isAllowedCategory(last.categoryID)
        let amount = amountString.trimmingCharacters(in: .whitespaces).isEmpty
        guard account || category || amount else { return nil }
        return (account, category, amount)
    }

    /// "Last time: 🍜 Food · $6.50".
    var lastTimeLabel: String? {
        guard let last = lastTimeMatch, lastTimeOffer != nil else { return nil }
        var parts: [String] = []
        if let category = transactionStore.categories.first(where: { $0.id == last.categoryID }) {
            parts.append(category.emoji.isEmpty ? category.name : "\(category.emoji) \(category.name)")
        }
        parts.append(last.amount.formattedCurrency(symbol: currencySymbol))
        return "Last time: " + parts.joined(separator: " · ")
    }

    func applyLastTime() {
        guard let last = lastTimeMatch, let offer = lastTimeOffer else { return }
        if offer.account {
            accountID = last.accountID
            accountIsDefault = false
        }
        if offer.category { categoryID = last.categoryID }
        if offer.amount { amountString = Self.plainAmount(last.amount) }
        Haptics.selectionChanged()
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
        accountIsDefault = true
        if type == .transfer, transferTargetAccountID == id {
            transferTargetAccountID = nil
        }
    }
}
