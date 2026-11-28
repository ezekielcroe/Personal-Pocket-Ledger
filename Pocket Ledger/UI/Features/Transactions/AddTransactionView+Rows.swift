//
//  AddTransactionView+Rows.swift
//  Pocket Ledger
//
//  Add Transaction: form rows, the amount preview and category chips.
//

import SwiftUI

extension AddTransactionView {

    // MARK: - Row Builders

    func pickerRow(label: String, value: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(label)
                Spacer()
                Text(value ?? "Choose")
                    .foregroundColor(.secondary)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .foregroundColor(.primary)
    }

    func dateChip(_ title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline)
                .fontWeight(.medium)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(isSelected ? Color.accentColor.opacity(0.18) : Color(.secondarySystemBackground))
                .foregroundColor(isSelected ? .accentColor : .primary)
                .cornerRadius(8)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    func operatorButton(_ systemImage: String, insert symbol: String, label: String) -> some View {
        Button {
            amountString.append(symbol)
        } label: {
            Image(systemName: systemImage)
        }
        .accessibilityLabel(label)
    }

    @ViewBuilder
    func suggestionRow(_ suggestion: RemarkSuggestion) -> some View {
        HStack(spacing: 10) {
            if suggestion.kind == .phrase,
               let id = suggestion.usualCategoryID,
               let emoji = transactionStore.categories.first(where: { $0.id == id })?.emoji,
               !emoji.isEmpty {
                Text(emoji)
                    .font(.caption)
            } else {
                Image(systemName: suggestion.kind == .phrase ? "clock.arrow.circlepath" : "text.cursor")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Text(suggestion.text)
                .foregroundColor(.primary)
            Spacer()
        }
    }

    // MARK: - Amount Preview

    /// "= $22.50" while the amount contains a calculation; nil for a plain
    /// number. A leading minus alone doesn't count as a calculation.
    var amountPreview: (text: String, isValid: Bool)? {
        let trimmed = amountString.trimmingCharacters(in: .whitespaces)
        let operators: Set<Character> = ["+", "-", "*", "/", "×", "÷"]
        guard trimmed.dropFirst().contains(where: { operators.contains($0) }) else { return nil }
        if let value = MathParser.evaluate(trimmed) {
            return ("= " + value.formattedCurrency(symbol: currencySymbol), true)
        }
        return ("Not a valid calculation", false)
    }

    static func plainAmount(_ amount: Decimal) -> String {
        Formatters.plainAmount(amount)
    }

    // MARK: - Category Chips

    /// Up to five categories for the current type, most used first. The
    /// selected category is always shown, even if it isn't a frequent one.
    var categoryChips: [Category] {
        guard let categoryType = CategoryType(rawValue: type.rawValue) else { return [] }
        var chips = transactionStore.suggestedCategories(for: categoryType, limit: 5)
        if let id = categoryID,
           !chips.contains(where: { $0.id == id }),
           let selected = transactionStore.categories.first(where: { $0.id == id }) {
            chips = [selected] + chips.prefix(4)
        }
        return chips
    }

    /// "More" appears only when some categories aren't already chips.
    func showsMoreCategoriesChip(besides chips: [Category]) -> Bool {
        guard let categoryType = CategoryType(rawValue: type.rawValue) else { return false }
        let shown = chips.filter { !$0.isSystemCategory && !$0.isArchived }.count
        return transactionStore.selectableCategoryCount(for: categoryType) > shown
    }

    func selectCategory(_ id: UUID) {
        categoryID = id
        Haptics.selectionChanged()
        // Move on to the remark unless one is already written.
        if remark.trimmingCharacters(in: .whitespaces).isEmpty {
            focusedField = .remark
        }
    }
}
