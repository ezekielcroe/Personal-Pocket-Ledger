//
//  DeleteConfirmation.swift
//  Pocket Ledger
//
//  One way of asking before something is deleted: the dialog names the
//  item and says what happens to anything that depends on it.
//

import SwiftUI

/// A second, safer choice offered next to Delete, such as Archive.
struct DeletionAlternative {
    let label: String
    let action: () -> Void
}

extension View {
    /// Asks before deleting `item`. Set the binding to the item to ask;
    /// it's cleared when the dialog closes.
    func confirmingDeletion<Item>(
        of item: Binding<Item?>,
        title: @escaping (Item) -> String,
        message: @escaping (Item) -> String,
        alternative: @escaping (Item) -> DeletionAlternative? = { _ in nil },
        delete: @escaping (Item) -> Void
    ) -> some View {
        confirmationDialog(
            item.wrappedValue.map(title) ?? "",
            isPresented: Binding(get: { item.wrappedValue != nil },
                                 set: { if !$0 { item.wrappedValue = nil } }),
            titleVisibility: .visible,
            presenting: item.wrappedValue
        ) { value in
            Button("Delete", role: .destructive) {
                Haptics.notify(.warning)
                withAnimation { delete(value) }
            }
            if let alternative = alternative(value) {
                Button(alternative.label) { withAnimation { alternative.action() } }
            }
            Button("Cancel", role: .cancel) {}
        } message: { value in
            Text(message(value))
        }
    }
}
