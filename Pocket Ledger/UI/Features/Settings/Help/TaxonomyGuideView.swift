//
//  TaxonomyGuideView.swift
//  Pocket Ledger
//
//  Guide: categories, remarks and buckets.
//

import SwiftUI

// MARK: - 3. Taxonomy

struct TaxonomyGuideView: View {
    var body: some View {
        List {
            Section(header: Text("The Orthogonal Strategy"),
                    footer: Text("Three independent dimensions of information. Each answers a different question.")) {
                GuideDetailRow(icon: "building.columns.fill", color: .accentColor,
                               title: "Account — Where",
                               description: "Which of your accounts was involved? (e.g. Amex Gold, Main Checking, Cash Wallet)")
                GuideDetailRow(icon: "folder.fill", color: .accentColor,
                               title: "Category — What",
                               description: "What is the broad nature of this transaction? (e.g. Housing, Food, Transport, Income)")
                GuideDetailRow(icon: "text.alignleft", color: .accentColor,
                               title: "Remark — Who / Why",
                               description: "The specific detail: who you paid, in plain words (Starbucks, Client lunch), and optionally why, as a #tag (#work, #datenight). One field, two kinds of detail.")
            }
            
            Section(header: Text("The Golden Rule")) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Categories should be broad. Remarks should be specific.")
                        .font(.body)
                        .fontWeight(.semibold)
                    Text("If you create a category for every coffee shop, your charts become unreadable. Instead, create one broad 'Food' category and write the shop name in the remark. You get clean charts and can search any shop name whenever you want.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 4)
            }
            
            Section(header: Text("Remarks & Autocomplete")) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("As you type a remark, the app suggests remarks you've used before, ranked by how often you use them and by the category you picked. Tapping a suggestion keeps your spelling consistent, so searches find everything.")
                        .font(.subheadline)
                    Text("When a remark matches one you've used before, the form shows what you did last time — category, account and amount — with buttons to reuse them. Nothing changes until you tap.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Divider()
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "gearshape.fill").foregroundColor(.secondary)
                        Text("Habit: Write the payee in the remark — 'Starbucks', 'Netflix', 'FairPrice'.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.tint)
                        Text("Result: Searching 'Starbucks' in Transactions finds every coffee run, with the total right there.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
            
            Section(header: Text("#Tags — The Why")) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("A payee says who; a tag says why. Add one anywhere in a remark: \"Dinner at Lolla #datenight\", \"Taxi #work\". Tags show in colour, and typing # suggests the tags you've used, so they stay consistent.")
                        .font(.subheadline)
                    Divider()
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "number").foregroundColor(.accentColor)
                        Text("Use tags for things that cut across payees and categories — a project, a trip, a person, a claimable expense. Keep payees as plain words.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
            
            Section(header: Text("Buckets — Grouping Remarks")) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("A bucket is a named umbrella over remark terms. \"Coffee\" with the terms starbucks, *bean and #coffee counts every transaction whose remark matches any of them.")
                        .font(.subheadline)
                    VStack(alignment: .leading, spacing: 4) {
                        termRule("star", "words starting with star — Starbucks, not Mustard")
                        termRule("\"bar\"", "only the word bar — not Barber")
                        termRule("joe's coffee", "those words, in order")
                        termRule("#work", "exactly that tag — not #workout")
                        termRule("*bean", "anywhere, even mid-word — Coffeebean")
                    }
                    Text("While you edit a bucket, a preview lists the remarks it catches, with a count beside each term. Use it to spot terms that catch too much.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Divider()
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "clock.arrow.2.circlepath").foregroundStyle(.tint)
                        Text("Buckets are searches, not labels. Add a term today and it retroactively groups every matching transaction you've ever recorded.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "gearshape.fill").foregroundColor(.secondary)
                        Text("Manage them in Settings → Remark Buckets, or save one straight from the Remark Lookup on the Insights page.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
            
            Section(header: Text("Suggested Starting Setup")) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Categories (broad, permanent):")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                    tagChipRow(["🍱 Food", "🏠 Housing", "🚗 Transport", "💰 Income", "🎨 Lifestyle", "🏥 Health"])
                    
                    Text("Remarks (specific, written as you go):")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .padding(.top, 4)
                    tagChipRow(["Starbucks", "FairPrice", "Netflix", "Client lunch", "Anniversary dinner"])
                    
                    Text("Tags (optional, for why):")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .padding(.top, 4)
                    tagChipRow(["#work", "#datenight", "#japantrip", "#claimable"])
                }
                .padding(.vertical, 4)
            }
        }
        .navigationTitle("Taxonomy")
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
    
    private func tagChipRow(_ items: [String]) -> some View {
        FlowLayout(spacing: 6) {
            ForEach(items, id: \.self) { item in
                Text(item)
                    .font(.caption)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color(.secondarySystemBackground))
                    .clipShape(Capsule())
            }
        }
    }
}
