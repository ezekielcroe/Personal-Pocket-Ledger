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

/// A bar pinned to the bottom of a list for its main actions: within reach
/// of a thumb, and the list ends above it rather than scrolling under a
/// floating button.
struct BottomActionBar<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 12) { content }
            .controlSize(.large)
            .fontWeight(.semibold)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            // The system bar material matches whatever sits behind it (a
            // grouped list, a sidebar, dark mode); the hairline gives it
            // the hard edge the UX profile asks of any translucent surface.
            .background {
                Rectangle().fill(.bar)
                    .overlay(alignment: .top) { Divider() }
                    .ignoresSafeArea(edges: [.horizontal, .bottom])
            }
    }
}
