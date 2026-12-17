//
//  InsightsView+Changes.swift
//  Pocket Ledger
//
//  Insights: What Changed, Bills & Subscriptions, and the spending
//  calendar (regular width only).
//

import SwiftUI

extension InsightsView {

    // MARK: - What Changed

    /// The few things furthest from their usual, each said in words with a
    /// bar against a "usual" marker. Hidden until there's enough history.
    @ViewBuilder
    var whatChangedCard: some View {
        if let movers = result.movers {
            VStack(alignment: .leading, spacing: 10) {
                Text("What Changed")
                    .font(.headline)

                if movers.rows.isEmpty {
                    Text("Nothing unusual this \(viewModel.periodNoun).")
                        .font(.subheadline)
                    Text("You've spent about what you usually do \(viewModel.isInProgress ? "by this point" : "in a \(viewModel.periodNoun)"): \(movers.typicalSpending.money.formattedCurrency(symbol: currencySymbol)).")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(.secondary)
                } else {
                    VStack(spacing: 0) {
                        ForEach(movers.rows) { row in
                            if row.id != movers.rows.first?.id { Divider() }
                            NavigationLink {
                                InsightItemDetailView(key: itemKey(for: row.item), title: row.name,
                                                      emoji: row.emoji, insights: viewModel)
                            } label: {
                                moverRow(row)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Text("“Usual” is the middle of your last \(viewModel.timeRange == .thisWeek ? 8 : 6) \(viewModel.periodNoun)s\(viewModel.isInProgress ? " at the same point" : ""), one-offs left out.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .insightCard()
        }
    }

    func itemKey(for item: MoverItem) -> InsightItemKey {
        switch item {
        case .category(let id):         return .category(id)
        case .entity(let field, let k): return .entity(field, k)
        case .income:                   return .flow(.income)
        }
    }

    func moverRow(_ row: MoverRow) -> some View {
        let tint: Color = row.item == .income ? .flowIncome : .flowSpent
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                moverIcon(row)
                    .frame(width: 22)
                Text(row.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(changeText(row))
                    .font(.subheadline.monospacedDigit())
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundColor(.secondary.opacity(0.6))
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(comparisonText(row))
                    .font(.subheadline.monospacedDigit())
                    .foregroundColor(.secondary)
                if !row.isNew {
                    MoverBar(current: row.current, usual: row.typical.median, tint: tint)
                }
                if let reason = reasonText(row) {
                    Text(reason)
                        .font(.caption.monospacedDigit())
                        .foregroundColor(.secondary)
                }
            }
            .padding(.leading, 30)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.name)
        .accessibilityValue([changeText(row), comparisonText(row), reasonText(row)].compactMap { $0 }.joined(separator: ". "))
    }

    @ViewBuilder
    func moverIcon(_ row: MoverRow) -> some View {
        if !row.emoji.isEmpty {
            Text(row.emoji)
        } else {
            Image(systemName: moverSymbol(row.item))
                .foregroundColor(.secondary)
        }
    }

    func moverSymbol(_ item: MoverItem) -> String {
        switch item {
        case .category:             return "tag"
        case .entity(.who, _):      return "person"
        case .entity(.place, _):    return "mappin"
        case .entity(.tag, _):      return "number"
        case .income:               return "arrow.down.left"
        }
    }

    /// "+$160", "−$90" or "New".
    func changeText(_ row: MoverRow) -> String {
        if row.isNew { return "New" }
        let sign = row.change >= 0 ? "+" : "−"
        return sign + abs(row.change).money.formattedCurrency(symbol: currencySymbol)
    }

    /// "$420 so far · usually $260 by now", or "$85, first time".
    func comparisonText(_ row: MoverRow) -> String {
        let now = row.current.money.formattedCurrency(symbol: currencySymbol)
        if row.isNew { return "\(now), the first time in your recent history" }
        let usual = row.typical.median.money.formattedCurrency(symbol: currencySymbol)
        return viewModel.isInProgress
            ? "\(now) so far · usually \(usual) by now"
            : "\(now) · usually \(usual)"
    }

    /// "More visits: 14, usually about 9", from whichever of visit count
    /// and average ticket moved more.
    func reasonText(_ row: MoverRow) -> String? {
        guard let driver = MoversRanker.driver(for: row) else { return nil }
        switch driver {
        case .moreVisits, .fewerVisits:
            let count = row.count ?? 0
            let usual = Int((row.typicalCount ?? 0).rounded())
            return "\(driver == .moreVisits ? "More" : "Fewer") visits: \(count), usually about \(usual)"
        case .biggerPurchases, .smallerPurchases:
            let average = (row.average ?? 0).money.formattedCurrency(symbol: currencySymbol)
            let usual = (row.typicalAverage ?? 0).money.formattedCurrency(symbol: currencySymbol)
            return "\(driver == .biggerPurchases ? "Bigger" : "Smaller") purchases: \(average) each, usually about \(usual)"
        }
    }

    // MARK: - Bills & Subscriptions

    @ViewBuilder
    var billsCard: some View {
        if !result.bills.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Bills & Subscriptions")
                        .font(.headline)
                    Spacer()
                    Text("\(result.billsMonthlyTotal.formattedCurrency(symbol: currencySymbol)) a month")
                        .font(.subheadline.monospacedDigit())
                        .foregroundColor(.secondary)
                }
                VStack(spacing: 0) {
                    ForEach(result.bills) { bill in
                        if bill.id != result.bills.first?.id { Divider() }
                        NavigationLink {
                            InsightDrillDownView(title: bill.payee, subtitle: bill.cadence.rawValue,
                                                 transactions: transactionStore.transactions.filter {
                                                     bill.transactionIDs.contains($0.id)
                                                 },
                                                 footnote: "The most recent payments that make this look like a regular bill.")
                        } label: {
                            billRow(bill)
                        }
                        .buttonStyle(.plain)
                    }
                }
                Text("Found from payments to the same Who at a steady rhythm and price. The monthly figure leaves out any not seen lately.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .insightCard()
        }
    }

    func billRow(_ bill: RecurringBill) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(bill.payee)
                    .font(.subheadline.weight(.medium))
                Text(billStatus(bill))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
            Text(bill.usualAmount.formattedCurrency(symbol: currencySymbol))
                .font(.subheadline.monospacedDigit())
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundColor(.secondary.opacity(0.6))
        }
        .padding(.vertical, 10)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    func billStatus(_ bill: RecurringBill) -> String {
        if bill.isOverdue {
            return "\(bill.cadence.rawValue) · Not seen since \(bill.lastSeen.formatted(.dateTime.day().month(.abbreviated)))"
        }
        return "\(bill.cadence.rawValue) · Next around \(bill.nextExpected.formatted(.dateTime.day().month(.abbreviated)))"
    }

    // MARK: - Calendar

    /// Spending per day as a calendar. Weeks and months only: a year has
    /// too many days for cells you can tap.
    @ViewBuilder
    var heatmapCard: some View {
        if viewModel.timeRange == .thisWeek || viewModel.timeRange == .thisMonth {
            VStack(alignment: .leading, spacing: 8) {
                Text("Spending by Day")
                    .font(.headline)
                SpendingHeatmap(interval: viewModel.currentDateInterval, daily: result.dailySpending,
                                currencySymbol: currencySymbol) { day in
                    openedDay = day
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .insightCard()
        }
    }
}
