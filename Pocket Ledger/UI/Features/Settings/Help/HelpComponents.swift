//
//  HelpComponents.swift
//  Pocket Ledger
//
//  Rows and layouts shared by the guides.
//

import SwiftUI

// MARK: - Reusable Components

struct ManualRow: View {
    let icon: String
    let color: Color
    let title: String
    let subtitle: String
    
    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(color)
                .frame(width: 32)
            
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

struct GuideDetailRow: View {
    let icon: String
    let color: Color
    let title: String
    let description: String
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .foregroundColor(color)
                .frame(width: 24)
                .padding(.top, 2)
            
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                Text(description)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
    }
}

/// A guide row led by the account type's own symbol and colour, so the
/// guides show the same icons as the Accounts list.
struct AccountTypeGuideRow: View {
    let type: AccountType
    let title: String
    let description: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            AccountTypeIcon(type: type, size: 20)
                .frame(width: 24)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                Text(description)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

struct HotkeyDisplayRow: View {
    let keys: [String]
    let action: String
    
    var body: some View {
        HStack {
            HStack(spacing: 4) {
                ForEach(keys, id: \.self) { key in
                    Text(key)
                        .font(.subheadline.monospacedDigit())
                        .fontWeight(.semibold)
                        .foregroundColor(.primary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 5)
                        .background(Color.secondary.opacity(0.2))
                        .cornerRadius(5)
                }
            }
            Spacer()
            Text(action)
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
    }
}

struct SwipeGuideRow: View {
    let direction: String
    let color: Color
    let action: String
    let icon: String
    
    var body: some View {
        HStack {
            Text(direction)
                .font(.subheadline)
            Spacer()
            HStack(spacing: 5) {
                Image(systemName: icon)
                Text(action)
            }
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundColor(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(color)
            .cornerRadius(5)
        }
    }
}
