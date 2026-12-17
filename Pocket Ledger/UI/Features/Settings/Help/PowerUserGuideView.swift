//
//  PowerUserGuideView.swift
//  Pocket Ledger
//
//  Guide: templates, reminders and shortcuts.
//

import SwiftUI

// MARK: - 6. Power User

struct PowerUserGuideView: View {
    var body: some View {
        List {
            Section(header: Text("Repeat Transactions")) {
                GuideDetailRow(icon: "doc.on.doc.fill", color: .accentColor,
                               title: "Templates",
                               description: "A pre-filled form for rent, salary or a subscription, listed under its account in the Add tab. Save one from the form's … menu. Swipe right on it to edit or add a reminder, left to delete; More → Templates lists them all.")
                GuideDetailRow(icon: "plus.square.on.square", color: .accentColor,
                               title: "Duplicate",
                               description: "Swipe right on any transaction for a copy dated today. Quicker than a template for a one-time repeat.")
            }

            Section(header: Text("Keyboard Shortcuts")) {
                HotkeyDisplayRow(keys: ["⌘", "1–5"], action: "Switch tabs")
                HotkeyDisplayRow(keys: ["⌘", "T"], action: "Open the Add tab")
                HotkeyDisplayRow(keys: ["⌘", "A"], action: "Add Account (on the Accounts tab)")
                HotkeyDisplayRow(keys: ["⌘", "G"], action: "Add Group")
            }

            Section(header: Text("Books and Backups")) {
                GuideDetailRow(icon: "books.vertical.fill", color: .primary,
                               title: "Multiple Books",
                               description: "Each book is a separate set of accounts, transactions and categories, such as personal and business. Switch in More → My Books.")
                GuideDetailRow(icon: "externaldrive.fill", color: .primary,
                               title: "Backup",
                               description: "A full copy of a book, for moving to a new device or keeping an archive.")
                GuideDetailRow(icon: "tablecells.fill", color: .secondary,
                               title: "CSV Export",
                               description: "Transactions in a date range, as a spreadsheet for taxes or another tool.")
            }
        }
        .navigationTitle("Power User")
    }
}
