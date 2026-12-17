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
                VStack(alignment: .leading, spacing: 8) {
                    Text("Most finance apps fill in the numbers for you, and you scroll past them.")
                        .font(.body)
                    Text("In Pocket Ledger you type every transaction yourself, on purpose.")
                        .font(.body)
                        .fontWeight(.medium)
                }
                .padding(.vertical, 4)
            }

            Section(header: Text("Active Guardianship")) {
                GuideDetailRow(
                    icon: "hand.raised.fill", color: .accentColor,
                    title: "The Weight of Money",
                    description: "Recording each purchase by hand makes you notice it, and noticing is what changes habits."
                )
                GuideDetailRow(
                    icon: "brain", color: .accentColor,
                    title: "Behavioural, Not Analytical",
                    description: "Focus on the habit of recording. You don't need every cent to match; Insights are what consistent tracking earns you."
                )
                GuideDetailRow(
                    icon: "eye.fill", color: .accentColor,
                    title: "You Are the Bank",
                    description: "The app holds what you tell it. Reconciling against your bank keeps it accurate."
                )
            }

            Section(header: Text("The Design Principles")) {
                GuideDetailRow(
                    icon: "lock.fill", color: .primary,
                    title: "Your Data, Your Call",
                    description: "Your books stay on your device unless you export them or turn on iCloud sync, which encrypts them so only your devices can read them. No sign-up, no subscription, and no Pocket Ledger servers."
                )
                GuideDetailRow(
                    icon: "figure.mind.and.body", color: .primary,
                    title: "Mindful, Not Automatic",
                    description: "Nothing is recorded, categorised or moved without you. Shortcuts are offered, and you decide whether to use them."
                )
                GuideDetailRow(
                    icon: "hand.tap.fill", color: .primary,
                    title: "Capture Is the Job",
                    description: "Every convenience in the app exists to make recording a purchase quick."
                )
                GuideDetailRow(
                    icon: "scalemass.fill", color: .primary,
                    title: "Consistency Over Precision",
                    description: "A balance that's $1.50 off but updated daily beats a perfect one checked monthly. Reconcile, plug the gap, and move on."
                )
            }
        }
        .navigationTitle("Philosophy")
    }
}
