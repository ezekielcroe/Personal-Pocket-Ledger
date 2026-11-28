//
//  InterfaceGuideView.swift
//  Pocket Ledger
//
//  Guide: gestures and layout.
//

import SwiftUI

// MARK: - 5. Interface

struct InterfaceGuideView: View {
    var body: some View {
        List {
            Section {
                Text("The interface is designed for how you actually use your phone — one hand, thumb-first, on the move.")
                    .font(.body)
                    .foregroundColor(.secondary)
                    .padding(.vertical, 4)
            }
            
            Section(header: Text("Ergonomics")) {
                GuideDetailRow(icon: "arrow.down.to.line", color: .accentColor,
                               title: "Bottom-Heavy Controls",
                               description: "The Save and Add buttons live at the bottom of the screen, just above the keyboard. No reaching for the top corners. \"Save and Add Another\" saves and starts the next entry with the same account, category and date; a banner confirms each one.")
                GuideDetailRow(icon: "plus.circle.fill", color: .accentColor,
                               title: "Add Bar",
                               description: "Accounts and Transactions keep their main actions in a bar at the bottom of the list, within reach of your thumb. The list stops above it, so nothing hides underneath.")
                GuideDetailRow(icon: "eye.slash", color: .secondary,
                               title: "Collapse Sections",
                               description: "Any section header can be tapped to collapse that group. Use this to reduce visual noise when you only care about certain account types.")
            }
            
            Section(header: Text("The Math Engine")) {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Every amount field is a calculator.", systemImage: "function")
                        .font(.headline)
                    Text("Scenario: You paid for dinner ($45.00) and split it with a friend.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    HStack(spacing: 4) {
                        Text("Type:")
                            .font(.subheadline).fontWeight(.semibold)
                        Text("45.00 / 2")
                            .font(.subheadline).monospaced()
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Color(.secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                    }
                    Text("The result ($22.50) appears under the field as you type, and that's what gets saved. Use the + − × ÷ keys above the keypad; you can chain operators (12 + 5.50 + 3) and use brackets on a hardware keyboard.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 4)
            }
            
            Section(header: Text("Remark Autocomplete")) {
                VStack(alignment: .leading, spacing: 10) {
                    Label("The remark field completes your remarks.", systemImage: "text.cursor")
                        .font(.headline)
                    Text("As you type, the app suggests whole remarks you've used (\"Anniversary dinner\") and single words that complete the one you're typing. Tap a suggestion to use it; a space is added so you can keep going. Type # to get your tags instead.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Text("Return completes only a suggestion that starts with what you've typed — \"Star\" becomes \"Starbucks\", but \"bean\" won't become \"Coffeebean\", and a word you've used before is left as typed. Otherwise Return finishes the remark. On iPad and Mac hardware keyboards, Tab works the same way.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Text("Accepting suggestions keeps your spelling consistent, which is what makes searches and buckets reliable.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 4)
            }
            
            Section(header: Text("Swipe Gestures")) {
                SwipeGuideRow(direction: "Right →", color: .accentColor, action: "Edit", icon: "pencil")
                SwipeGuideRow(direction: "Right →", color: .gray, action: "Duplicate", icon: "plus.square.on.square")
                SwipeGuideRow(direction: "← Left", color: .gray, action: "Archive", icon: "archivebox.fill")
                SwipeGuideRow(direction: "← Left", color: .problem, action: "Delete", icon: "trash.fill")
            }
            
            Section(header: Text("Multi-Select")) {
                GuideDetailRow(icon: "checkmark.circle", color: .accentColor,
                               title: "Batch Operations on Transactions",
                               description: "Tap the select button (top right on the Transactions tab) to enter multi-select mode. Select multiple transactions to delete them at once.")
            }
        }
        .navigationTitle("Interface")
    }
}
