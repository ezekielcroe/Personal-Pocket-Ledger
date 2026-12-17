//
//  InsightsView+Breakdown.swift
//  Pocket Ledger
//
//  Insights: the breakdown, as ranked bars in one hue. Its dimension
//  (Category, Account, Group, Bucket, Who, Place, Tag) only changes how this
//  card groups the page's data.
//

import SwiftUI

extension InsightsView {

    /// Group mode needs a group; Who, Place and Tag need data in that field
    /// (whatever the form's field settings say). Buckets are always offered,
    /// with a way to make the first one.
    var availableBreakdownModes: [BreakdownMode] {
        let fields = result.entityFieldsWithData
        return BreakdownMode.allCases.filter { mode in
            switch mode {
            case .group: return !accountStore.accountGroups.isEmpty
            case .who:   return fields.contains(.who)
            case .place: return fields.contains(.place)
            case .tag:   return fields.contains(.tag)
            default:     return true
            }
        }
    }

    var breakdownSearchable: Bool {
        [.who, .place, .tag].contains(viewModel.breakdownMode)
    }

    var breakdownSearchPrompt: String {
        switch viewModel.breakdownMode {
        case .who:   return "Search people and businesses"
        case .place: return "Search places"
        default:     return "Search tags"
        }
    }

    var breakdownRows: [AnalyticsItem] {
        let query = breakdownSearch.trimmingCharacters(in: .whitespaces)
        guard breakdownSearchable, !query.isEmpty else { return result.breakdown }
        return result.breakdown.filter {
            $0.itemKey != nil && $0.name.localizedCaseInsensitiveContains(query)
        }
    }

    /// The Spent or Income colour, matching the card's own switch.
    var breakdownTint: Color {
        viewModel.showsSpending ? .flowSpent : .flowIncome
    }

    /// A card title word that opens a menu: tinted, with the menu chevron.
    func headerMenuLabel(_ text: String) -> some View {
        HStack(spacing: 4) {
            Text(text)
            Image(systemName: "chevron.up.chevron.down")
                .font(.caption.weight(.semibold))
        }
        .font(.headline)
        .fixedSize()
        .frame(minHeight: 44)
    }

    var breakdownCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                Menu {
                    Picker("Flow", selection: $viewModel.showsSpending) {
                        Text("Spending").tag(true)
                        Text("Income").tag(false)
                    }
                } label: {
                    headerMenuLabel(viewModel.showsSpending ? "Spending" : "Income")
                }
                .accessibilityLabel("Show")
                .accessibilityValue(viewModel.showsSpending ? "Spending" : "Income")
                Text(" by")
                    .font(.headline)
                    .fixedSize()
                Text(" ").font(.headline)
                Menu {
                    Picker("Breakdown", selection: $viewModel.breakdownMode) {
                        ForEach(availableBreakdownModes, id: \.self) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                } label: {
                    headerMenuLabel(viewModel.breakdownMode.rawValue)
                }
                .accessibilityLabel("Group by")
                .accessibilityValue(viewModel.breakdownMode.rawValue)
                Spacer(minLength: 0)
            }

            if breakdownSearchable {
                SearchField(prompt: breakdownSearchPrompt, text: $breakdownSearch)
            }

            if result.breakdown.isEmpty {
                contentUnavailableView
            } else if breakdownRows.isEmpty {
                Text("Nothing matches “\(breakdownSearch)” this \(viewModel.periodNoun).")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .padding(.vertical, 12)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(breakdownRows) { item in
                        if item.id != breakdownRows.first?.id { Divider() }
                        NavigationLink {
                            destination(for: item)
                        } label: {
                            BreakdownBarRow(
                                item: item,
                                scale: result.breakdownScale,
                                showsPercentage: result.breakdownShowsPercentages,
                                currencySymbol: currencySymbol,
                                barTint: breakdownTint
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                if !result.breakdownShowsPercentages {
                    Text(overlapNote)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        .insightCard()
    }

    var overlapNote: String {
        switch viewModel.breakdownMode {
        case .bucket: return "One transaction can count toward several buckets, so the rows can add up to more than the total."
        case .who:    return "A transaction with several people counts toward each of them."
        case .tag:    return "A transaction with several tags counts toward each of them."
        default:      return "Rows can overlap."
        }
    }

    /// Named rows open item detail; catch-all rows open their transactions.
    @ViewBuilder
    func destination(for item: AnalyticsItem) -> some View {
        if let key = item.itemKey {
            InsightItemDetailView(key: key, title: item.name, emoji: item.emoji, insights: viewModel,
                                  account: item.kind == .account ? accountStore.accounts.first { $0.id == item.id } : nil,
                                  group: item.kind == .group ? accountStore.accountGroups.first { $0.id == item.id } : nil)
        } else {
            switch item.kind {
            case .unmatched:
                InsightDrillDownView(title: "Unmatched", subtitle: periodLabel,
                                     transactions: item.transactions,
                                     footnote: "Not caught by any bucket.",
                                     suggestsBucketTerms: true)
            case .ungrouped:
                InsightDrillDownView(title: item.name, subtitle: periodLabel,
                                     transactions: item.transactions,
                                     footnote: "Accounts that aren't in any group.")
            default:
                InsightDrillDownView(title: item.name, subtitle: periodLabel,
                                     transactions: item.transactions)
            }
        }
    }

    @ViewBuilder
    var contentUnavailableView: some View {
        if viewModel.breakdownMode == .bucket && transactionStore.remarkBuckets.isEmpty {
            ContentUnavailableView {
                Label("No Buckets Yet", systemImage: "text.magnifyingglass")
            } description: {
                Text("A bucket gathers transactions under one name, like Coffee for every café you visit.")
            } actions: {
                NavigationLink("Create a Bucket", destination: ManageBucketsView())
                    .buttonStyle(.bordered)
            }
        } else if isFilterActive {
            ContentUnavailableView {
                Label("Nothing Matches These Filters", systemImage: "line.3.horizontal.decrease.circle")
            } description: {
                Text("No \(viewModel.showsSpending ? "spending" : "income") in this \(viewModel.periodNoun) passes the current filters.")
            } actions: {
                Button("Clear All Filters") { viewModel.resetFilters() }
                    .buttonStyle(.bordered)
            }
        } else {
            ContentUnavailableView {
                Label("No \(viewModel.showsSpending ? "Spending" : "Income") This \(viewModel.periodNoun.capitalized)",
                      systemImage: "tray")
            } description: {
                Text("Transactions you record show up here, broken down by \(viewModel.breakdownMode.rawValue.lowercased()).")
            } actions: {
                if viewModel.supportsNavigation {
                    Button("Show Previous \(viewModel.periodNoun.capitalized)") { viewModel.goBack() }
                        .buttonStyle(.bordered)
                }
            }
        }
    }
}
