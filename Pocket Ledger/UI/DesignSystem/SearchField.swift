//
//  SearchField.swift
//  Pocket Ledger
//
//  The search box used on lists and pickers.
//

import SwiftUI

struct SearchField: View {
    let prompt: String
    @Binding var text: String
    /// Lets the caller move focus into the field.
    var focus: FocusState<Bool>.Binding?
    var submitLabel: SubmitLabel = .search
    var onSubmit: () -> Void = {}

    var body: some View {
        HStack {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.secondary)
                .accessibilityHidden(true)
            field
                .submitLabel(submitLabel)
                .autocorrectionDisabled()
                .onSubmit(onSubmit)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                }
                .accessibilityLabel("Clear search")
            }
        }
        .padding(10)
        .background(Color(.secondarySystemBackground))
        .cornerRadius(10)
    }

    @ViewBuilder
    private var field: some View {
        if let focus {
            TextField(prompt, text: $text).focused(focus)
        } else {
            TextField(prompt, text: $text)
        }
    }
}

/// The round blue "+" button that floats over a list.
struct FloatingAddButton: View {
    var accessibilityLabel = "Add"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.title2.weight(.bold))
                .foregroundColor(.white)
                .frame(width: 56, height: 56)
                .background(Color.blue)
                .clipShape(Circle())
                .shadow(color: .black.opacity(0.3), radius: 4, x: 0, y: 4)
        }
        .accessibilityLabel(accessibilityLabel)
    }
}
