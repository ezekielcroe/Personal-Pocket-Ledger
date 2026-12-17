//
//  TaxonomyGuideView.swift
//  Pocket Ledger
//
//  Guide: categories, remarks and buckets.
//

import SwiftUI

// MARK: - 3. Categories & Remarks

struct TaxonomyGuideView: View {
    var body: some View {
        List {
            Section(header: Text("Three Questions"),
                    footer: Text("Keep categories broad and remarks specific. A category per coffee shop makes charts unreadable; one Food category with the shop in the remark keeps them clean and searchable.")) {
                GuideDetailRow(icon: "building.columns.fill", color: .accentColor,
                               title: "Account: Where From",
                               description: "Main Checking, Amex, Cash.")
                GuideDetailRow(icon: "folder.fill", color: .accentColor,
                               title: "Category: What Kind",
                               description: "Food, Housing, Transport, Income.")
                GuideDetailRow(icon: "text.alignleft", color: .accentColor,
                               title: "Remark: Who and Why",
                               description: "The payee in plain words, plus an optional #tag for why: \"Starbucks #work\".")
            }

            Section(header: Text("Remarks")) {
                GuideDetailRow(icon: "text.cursor", color: .accentColor,
                               title: "Suggestions",
                               description: "Remarks you've used before are suggested as you type. Using them keeps spelling consistent, so searches find everything.")
                GuideDetailRow(icon: "clock", color: .accentColor,
                               title: "Last Time",
                               description: "A remark you've used before shows last time's category, account and amount, with buttons to reuse them.")
                GuideDetailRow(icon: "number", color: .accentColor,
                               title: "#Tags",
                               description: "For things that cut across payees and categories: a trip, a project, a claimable expense. Typing # suggests your tags.")
            }

            Section(header: Text("Buckets"),
                    footer: Text("Buckets regroup your whole history whenever you change a term. Manage them in More → Remark Buckets.")) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("A bucket groups remarks under one name. \"Coffee\" with starbucks, *bean and #coffee gathers every matching transaction.")
                        .font(.subheadline)
                    VStack(alignment: .leading, spacing: 4) {
                        termRule("star", "words starting with star: Starbucks, not Mustard")
                        termRule("\"bar\"", "only the word bar, not Barber")
                        termRule("joe's coffee", "those words, in order")
                        termRule("#work", "that tag exactly, not #workout")
                        termRule("*bean", "anywhere, even mid-word: Coffeebean")
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .navigationTitle("Categories & Remarks")
    }

    private func termRule(_ term: String, _ meaning: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(term)
                .font(.caption.monospaced())
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 4))
            Text(meaning)
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }
}
