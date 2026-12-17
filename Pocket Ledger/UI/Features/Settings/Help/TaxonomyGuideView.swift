//
//  TaxonomyGuideView.swift
//  Pocket Ledger
//
//  Guide: categories, transaction details and buckets.
//

import SwiftUI

// MARK: - 3. Categories & Details

struct TaxonomyGuideView: View {
    var body: some View {
        List {
            Section(header: Text("Three Questions"),
                    footer: Text("Keep categories broad and details specific. A category per coffee shop makes charts unreadable; one Food category with the shop in Who keeps them clean and searchable.")) {
                GuideDetailRow(icon: "building.columns.fill", color: .accentColor,
                               title: "Account: Where From",
                               description: "Main Checking, Amex, Cash.")
                GuideDetailRow(icon: "folder.fill", color: .accentColor,
                               title: "Category: What Kind",
                               description: "Food, Housing, Transport, Income.")
                GuideDetailRow(icon: "text.alignleft", color: .accentColor,
                               title: "Details: Who, Where and Why",
                               description: "The person or business, the place, and tags for why.")
            }

            Section(header: Text("Details"),
                    footer: Text("Choose which fields the form shows in More → Transaction Details. Turning one off never deletes what's saved.")) {
                GuideDetailRow(icon: "person", color: .accentColor,
                               title: "Who",
                               description: "People and businesses. Separate several with commas: \"Sam, Joe\".")
                GuideDetailRow(icon: "mappin", color: .accentColor,
                               title: "Place",
                               description: "One place. A comma stays part of it: \"ION Orchard, Level 4\".")
                GuideDetailRow(icon: "number", color: .accentColor,
                               title: "Tags",
                               description: "For things that cut across payees and categories: a trip, a project, a claimable expense. Separate with commas; a tag can be several words.")
                GuideDetailRow(icon: "text.alignleft", color: .accentColor,
                               title: "Note",
                               description: "Anything else. Remarks from before these fields existed live here and count as tags in Insights.")
                GuideDetailRow(icon: "clock", color: .accentColor,
                               title: "Last Time",
                               description: "Once Who matches someone you've paid before, the bar above the keyboard offers last time's category and amount.")
            }

            Section(header: Text("Buckets"),
                    footer: Text("Buckets regroup your whole history whenever you change a term. Manage them in More → Buckets.")) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("A bucket groups transactions under one name. \"Coffee\" with starbucks, *bean and #coffee gathers every transaction whose Who, Place, Tags or Note matches.")
                        .font(.subheadline)
                    VStack(alignment: .leading, spacing: 4) {
                        termRule("star", "words starting with star: Starbucks, not Mustard")
                        termRule("\"bar\"", "only the word bar, not Barber")
                        termRule("joe's coffee", "those words, in order")
                        termRule("#work", "that tag exactly, not workout")
                        termRule("who:sam", "only in Who; place:ion only in Place")
                        termRule("*bean", "anywhere, even mid-word: Coffeebean")
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .navigationTitle("Categories & Details")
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
