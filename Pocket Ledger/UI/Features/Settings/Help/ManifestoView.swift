//
//  ManifestoView.swift
//  Pocket Ledger
//
//  Guide: the ideas behind the app.
//

import SwiftUI

// MARK: - 1. Philosophy

struct ManifestoView: View {
    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Most finance apps are becoming frictionless; so you open the app, the numbers are already there, and you scroll past them.")
                        .font(.body)
                    Text("Pocket Ledger aims to encourage the opposite. You type every transaction in yourself.")
                        .font(.body)
                        .fontWeight(.medium)
                    Text("We want to make friction intentional.")
                        .font(.body)
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 4)
            }
            
            Section(header: Text("Active Guardianship")) {
                GuideDetailRow(
                    icon: "hand.raised.fill", color: .accentColor,
                    title: "The Weight of Money",
                    description: "When you manually record every purchase, you feel each one. Spending stops being invisible. Over time, this changes your relationship with money more effectively."
                )
                GuideDetailRow(
                    icon: "brain", color: .accentColor,
                    title: "Behavioural, Not Analytical",
                    description: "The goal isn't a perfect spreadsheet. It's awareness. You don't need to know exactly where every dollar went — you need to feel whether you're on track."
                )
                GuideDetailRow(
                    icon: "eye.fill", color: .accentColor,
                    title: "You Are the Bank",
                    description: "Pocket Ledger treats you as the authoritative source of your own financial truth. The app holds what you tell it. Reconciliation is how you verify the data."
                )
            }
            
            Section(header: Text("The Design Principles")) {
                GuideDetailRow(
                    icon: "lock.fill", color: .primary,
                    title: "Offline First",
                    description: "Your data never leaves your device unless you explicitly export it. No accounts, no subscriptions, no servers."
                )
                GuideDetailRow(
                    icon: "hand.tap.fill", color: .primary,
                    title: "Capture Is the Job",
                    description: "The conveniences in this app is to make the path from 'I just spent money' to 'it's recorded' feel easy and fast. Everything else is secondary."
                )
                GuideDetailRow(
                    icon: "scalemass.fill", color: .primary,
                    title: "Consistency Over Precision",
                    description: "A balance that's $1.50 off but tracked every day is more valuable than a perfect balance you check once a month. Use the Reconcile feature, then Move on."
                )
            }
        }
        .navigationTitle("Philosophy")
    }
}
