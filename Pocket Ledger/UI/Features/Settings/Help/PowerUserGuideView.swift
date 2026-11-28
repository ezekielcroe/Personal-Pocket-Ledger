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
            Section(header: Text("Templates")) {
                GuideDetailRow(icon: "doc.on.doc.fill", color: .accentColor,
                               title: "What They Are",
                               description: "A template is a pre-filled transaction form. Create one for anything you record repeatedly: rent, salary, a weekly grocery run, a subscription.")
                GuideDetailRow(icon: "bell.fill", color: .accentColor,
                               title: "Scheduled Reminders",
                               description: "Attach a reminder schedule to a template — daily, weekly on a chosen day, or monthly on a chosen date. At that time, a notification arrives. A monthly reminder on the 29th–31st comes on the last day of shorter months.")
                GuideDetailRow(icon: "arrow.forward.circle.fill", color: .accentColor,
                               title: "Open from the Reminder",
                               description: "Tapping the notification opens Pocket Ledger directly into the pre-filled form for that template. Review it, adjust the amount if needed, and tap Save. Done in seconds.")
            }
            
            Section(header: Text("Duplicate Instead of Retyping")) {
                GuideDetailRow(icon: "plus.square.on.square", color: .accentColor,
                               title: "Swipe Right on Any Transaction",
                               description: "Duplicate opens a new, pre-filled form — same account, category, amount, and remark, with today's date. One tap to save. For a repeat purchase, this is faster than a template.")
            }
            
            Section(header: Text("Keyboard Shortcuts (iPad / Mac)"),
                    footer: Text("Pocket Ledger supports full navigation with hardware keyboards.")) {
                HotkeyDisplayRow(keys: ["⌘", "1"], action: "Accounts tab")
                HotkeyDisplayRow(keys: ["⌘", "2"], action: "Transactions tab")
                HotkeyDisplayRow(keys: ["⌘", "3"], action: "Templates tab")
                HotkeyDisplayRow(keys: ["⌘", "4"], action: "Insights tab")
                HotkeyDisplayRow(keys: ["⌘", "5"], action: "More tab")
                HotkeyDisplayRow(keys: ["⌘", "T"], action: "New Transaction")
                HotkeyDisplayRow(keys: ["⌘", "A"], action: "New Account (on the Accounts tab)")
                HotkeyDisplayRow(keys: ["⌘", "G"], action: "New Account Group")
            }
            
            Section(header: Text("Multiple Books")) {
                GuideDetailRow(icon: "books.vertical.fill", color: .primary,
                               title: "What Books Are For",
                               description: "A book is a completely isolated set of accounts and transactions. Use multiple books if you want to keep personal finances separate from other finances.")
                GuideDetailRow(icon: "arrow.2.squarepath", color: .secondary,
                               title: "Switching Books",
                               description: "Open Settings and tap the book name at the top. Each book has its own accounts, transactions, categories, and templates.")
            }
            
            Section(header: Text("Backup & Export")) {
                GuideDetailRow(icon: "externaldrive.fill", color: .primary,
                               title: "JSON Backup",
                               description: "A full backup of everything — accounts, transactions, templates, and categories. Use this to move your data to a new device or keep a personal archive.")
                GuideDetailRow(icon: "tablecells.fill", color: .secondary,
                               title: "CSV Export",
                               description: "A flat spreadsheet export of transactions within a date range. Use this for tax purposes, sharing with an accountant, or importing into another tool.")
            }
        }
        .navigationTitle("Power User")
    }
}
