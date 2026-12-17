//
//  InsightCardSettings.swift
//  Pocket Ledger
//
//  Which Insights cards are shown. The order is fixed (the page reads as a
//  story: this period's result, whether you're on track, what stood out,
//  then history and detail); people only choose which cards appear.
//  Stored on this device as the list of hidden cards, so a card added in a
//  later version shows up by default.
//

import SwiftUI

enum InsightCard: String, CaseIterable, Identifiable {
    case whereItWent, pace, whatChanged, trend, calendar, breakdown, bills

    var id: String { rawValue }

    var title: String {
        switch self {
        case .whereItWent: return "Where It Went"
        case .pace:        return "Pace"
        case .whatChanged: return "What Changed"
        case .trend:       return "Income and Spending"
        case .calendar:    return "Spending by Day"
        case .breakdown:   return "Breakdown"
        case .bills:       return "Bills & Subscriptions"
        }
    }

    var detail: String {
        switch self {
        case .whereItWent: return "Income split into spent, saved and left over, with rates."
        case .pace:        return "Spending so far against your usual pace. Only while a period is running."
        case .whatChanged: return "The few things furthest from their usual amount."
        case .trend:       return "Income and spending side by side for recent periods."
        case .calendar:    return "Spending on each day. Weeks and months only."
        case .breakdown:   return "Spending or income by category, account, who, place or tag."
        case .bills:       return "Payments that repeat, and when the next is due."
        }
    }

    static let hiddenKey = "insightsHiddenCards"

    static func hidden(from stored: String) -> Set<InsightCard> {
        Set(stored.split(separator: ",").compactMap { InsightCard(rawValue: String($0)) })
    }

    static func store(_ hidden: Set<InsightCard>) -> String {
        allCases.filter(hidden.contains).map(\.rawValue).joined(separator: ",")
    }
}

/// The Edit Cards sheet: one switch per card, in page order.
struct InsightCardsSheet: View {
    @AppStorage(InsightCard.hiddenKey) private var hiddenStored = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(InsightCard.allCases) { card in
                        Toggle(isOn: binding(for: card)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(card.title)
                                Text(card.detail)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } footer: {
                    Text("Cards keep this order. Hiding one only leaves it off the page; the figures on other cards stay the same.")
                }
            }
            .navigationTitle("Edit Cards")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func binding(for card: InsightCard) -> Binding<Bool> {
        Binding {
            !InsightCard.hidden(from: hiddenStored).contains(card)
        } set: { shown in
            var hidden = InsightCard.hidden(from: hiddenStored)
            if shown { hidden.remove(card) } else { hidden.insert(card) }
            hiddenStored = InsightCard.store(hidden)
        }
    }
}
