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

            Section(header: Text("Suggestions"),
                    footer: Text("On a hardware keyboard, Tab takes the first suggestion when it starts with what you typed.")) {
                GuideDetailRow(icon: "text.cursor", color: .accentColor,
                               title: "Tap to Use",
                               description: "Values you've used before appear in the bar above the keyboard. In Who and Tags, a tapped value is followed by a comma so the next can follow.")
                GuideDetailRow(icon: "return", color: .accentColor,
                               title: "Return Moves On",
                               description: "Return goes from the amount to Who, Place, Tags and Note, skipping any you've turned off.")
            }

            Section(header: Text("Swipe a Transaction"),
                    footer: Text("On accounts, templates and categories, swipe right to edit and left to archive or delete. Each section of the Transactions tab starts with what came in and went out, and for yesterday and whole months, how that compares with usual.")) {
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
