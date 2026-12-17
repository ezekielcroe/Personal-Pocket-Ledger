//
//  AddTransactionView+Keyboard.swift
//  Pocket Ledger
//
//  Add Transaction: the keyboard bar and moving between fields. Return
//  goes Amount → Who → Place → Tags → Note → done, skipping fields that are
//  switched off. Suggestions and "Last time" sit in the bar, so typing
//  never adds rows to the form.
//

import SwiftUI

extension AddTransactionView {

    // MARK: - Field Order

    /// The field after `field` on screen, or nil after the last one.
    func nextField(after field: Field) -> Field? {
        let order: [Field] = [.amount] + visibleDetailFields
        guard let index = order.firstIndex(of: field), index + 1 < order.count else { return nil }
        return order[index + 1]
    }

    /// The first detail field still empty, if any.
    var firstEmptyDetailField: Field? {
        visibleDetailFields.first { field in
            switch field {
            case .who:    return whoText.trimmingCharacters(in: .whitespaces).isEmpty
            case .place:  return placeText.trimmingCharacters(in: .whitespaces).isEmpty
            case .tags:   return tagsText.trimmingCharacters(in: .whitespaces).isEmpty
            case .note:   return remark.trimmingCharacters(in: .whitespaces).isEmpty
            case .amount: return false
            }
        }
    }

    /// Return, Next or Done. From the amount, a missing account or category
    /// is asked for first; then focus moves to the next detail field.
    func moveToNextField(from field: Field) {
        tidy(field)
        if field == .amount {
            focusedField = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                checkAndPresentNextField(startingFrom: .account)
            }
            return
        }
        focusedField = nextField(after: field)
    }

    /// Trims the field the user is leaving, and the trailing ", " a list
    /// suggestion leaves behind.
    func tidy(_ field: Field) {
        switch field {
        case .who:    whoText = DetailFields.text(of: DetailFields.list(from: whoText))
        case .tags:   tagsText = DetailFields.text(of: DetailFields.list(from: tagsText))
        case .place:  placeText = DetailFields.clean(placeText)
        case .note:   remark = remark.trimmingCharacters(in: .whitespacesAndNewlines)
        case .amount: break
        }
    }

    // MARK: - Bar

    @ViewBuilder
    var keyboardBar: some View {
        if focusedField == .amount {
            HStack(spacing: 18) {
                operatorButton("plus", insert: "+", label: "Plus")
                operatorButton("minus", insert: "-", label: "Minus")
                operatorButton("multiply", insert: "*", label: "Times")
                operatorButton("divide", insert: "/", label: "Divided by")
            }
            .font(.body.weight(.semibold))
            Spacer()
            Button("Next") { moveToNextField(from: .amount) }
                .fontWeight(.semibold)
        } else if let field = focusedField {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if field == .who, let label = lastTimeLabel {
                        Button(action: applyLastTime) {
                            Label(label, systemImage: "clock.arrow.circlepath")
                                .lineLimit(1)
                        }
                        .buttonStyle(.bordered)
                        .accessibilityHint("Fills in what isn't set yet from your last time")
                    }
                    ForEach(fieldSuggestions) { suggestion in
                        Button(suggestion.text) { apply(suggestion) }
                            .buttonStyle(.bordered)
                            .lineLimit(1)
                    }
                }
                .font(.subheadline)
                .controlSize(.small)
            }
            Button(nextField(after: field) == nil ? "Done" : "Next") {
                moveToNextField(from: field)
            }
            .fontWeight(.semibold)
        }
    }
}
