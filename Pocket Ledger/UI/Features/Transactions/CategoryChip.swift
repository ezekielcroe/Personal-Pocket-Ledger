//
//  CategoryChip.swift
//  Pocket Ledger
//
//  One-tap category choice on the transaction form.
//

import SwiftUI

// MARK: - Category Chip

/// One-tap category choice on the transaction form.
struct CategoryChip: View {
    let category: Category
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if !category.emoji.isEmpty {
                    Text(category.emoji)
                }
                Text(category.name)
                    .lineLimit(1)
            }
            .font(.subheadline)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(isSelected ? Color.accentColor.opacity(0.18) : Color(.secondarySystemBackground),
                        in: Capsule())
            .overlay(Capsule().strokeBorder(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5))
            .foregroundColor(isSelected ? .accentColor : .primary)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
