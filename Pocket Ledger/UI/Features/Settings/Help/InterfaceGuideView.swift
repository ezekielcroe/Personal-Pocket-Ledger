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
            Section(header: Text("Within Thumb Reach")) {
                GuideDetailRow(icon: "arrow.down.to.line", color: .accentColor,
                               title: "Actions at the Bottom",
                               description: "Add and Save sit at the bottom of the screen. Save and Add Another keeps the account, category and date for the next entry.")
                GuideDetailRow(icon: "eye.slash", color: .secondary,
                               title: "Collapse Sections",
                               description: "Tap a section header to fold it away.")
            }

            Section(header: Text("Amounts Are Calculators")) {
                HStack(spacing: 8) {
                    Text("45 / 2")
                        .font(.subheadline).monospaced()
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color(.secondarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                    Text("saves $22.50. Use the + − × ÷ keys above the keypad.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 2)
            }

            Section(header: Text("Remark Suggestions"),
                    footer: Text("On a hardware keyboard, Tab works like Return.")) {
                GuideDetailRow(icon: "text.cursor", color: .accentColor,
                               title: "Tap to Use",
                               description: "Suggestions show whole remarks and words you've used. Type # for your tags.")
                GuideDetailRow(icon: "return", color: .accentColor,
                               title: "Return Completes a Match",
                               description: "\"Star\" becomes \"Starbucks\". A word that only appears mid-suggestion is left as you typed it.")
            }

            Section(header: Text("Swipe a Transaction"),
                    footer: Text("On accounts, templates and categories, swipe right to edit and left to archive or delete.")) {
                SwipeGuideRow(direction: "Right →", color: .gray, action: "Duplicate", icon: "plus.square.on.square")
                SwipeGuideRow(direction: "← Left", color: .problem, action: "Delete", icon: "trash.fill")
            }

            Section(header: Text("Select Several")) {
                GuideDetailRow(icon: "checkmark.circle", color: .accentColor,
                               title: "Edit on the Transactions Tab",
                               description: "Tap Edit, select transactions, then delete them together.")
            }
        }
        .navigationTitle("Interface")
    }
}
