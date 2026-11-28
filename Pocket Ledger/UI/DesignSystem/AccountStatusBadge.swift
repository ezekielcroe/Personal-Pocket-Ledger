//
//  AccountStatusBadge.swift
//  Pocket Ledger
//
//  Created by Zhi Zheng Yeo on 25/1/26.
//


import SwiftUI

// MARK: - Milestone or Type

/// A caption naming the account's milestone ("Paid Off", "Over Limit by
/// $150.00") with its symbol, or its type when there's nothing to call out.
struct MilestoneOrTypeLabel: View {
    @AppStorage("currencySymbol") private var currencySymbol: String = "$"
    let account: Account
    let balance: Decimal

    var body: some View {
        if let milestone = account.milestone(balance: balance) {
            Label(milestone.label(currencySymbol: currencySymbol), systemImage: milestone.symbol)
                .font(.caption)
                .foregroundStyle(milestone.color)
        } else {
            Text(account.accountType.rawValue)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Account Type Icon View

struct AccountTypeIcon: View {
    let type: AccountType
    let size: CGFloat
    
    init(type: AccountType, size: CGFloat = 20) {
        self.type = type
        self.size = size
    }
    
    var body: some View {
        if size >= 24 {
            // A row's leading icon: the type's symbol in white on a tile of
            // the type's colour, like the icons in Settings.
            Image(systemName: type.icon)
                .font(.system(size: size * 0.5, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(type.color, in: RoundedRectangle(cornerRadius: size * 0.25, style: .continuous))
                .accessibilityLabel(type.displayName)
        } else {
            // Inline next to text: the symbol alone, in the type's colour.
            Image(systemName: type.icon)
                .font(.caption)
                .foregroundStyle(type.color)
                .frame(width: size, height: size)
                .accessibilityLabel(type.displayName)
        }
    }
}
