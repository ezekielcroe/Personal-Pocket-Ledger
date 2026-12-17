//
//  WaterfallBuilder.swift
//  Pocket Ledger
//
//  Where It Went as a waterfall: income from zero, then money taken out of
//  Goals stacked on top of it (money you had to use this period), then
//  each outflow as a floating step down, ending in what's left over. Also the rates beside it: each flow as a share of
//  income, against its median in earlier periods.
//

import Foundation

nonisolated enum WaterfallKind: String, Hashable, Sendable, CaseIterable {
    case income, spent, fromGoals, saved, debtPaid, leftOver

    var title: String {
        switch self {
        case .income:    return "Income"
        case .spent:     return "Spent"
        case .fromGoals: return "From Goals"
        case .saved:     return "Saved"
        case .debtPaid:  return "Debt Paid"
        case .leftOver:  return "Left Over"
        }
    }
}

nonisolated struct WaterfallColumn: Identifiable, Hashable, Sendable {
    let kind: WaterfallKind
    /// Where the column starts and ends on the money axis.
    let start: Decimal
    let end: Decimal
    /// The column's own amount (always shown as its end label).
    var amount: Decimal { abs(end - start) }
    var id: WaterfallKind { kind }

    /// Left Over below zero.
    var isOverspent: Bool { kind == .leftOver && end < 0 }

    /// Income and Left Over stand on zero. The rest float between two
    /// levels, so their labels carry a sign to say which way they go.
    var isFloating: Bool { kind != .income && kind != .leftOver }
    var stepsUp: Bool { end > start }
}

nonisolated enum WaterfallBuilder {

    /// - Parameters:
    ///   - showsSaved: a Goal account exists or anything moved into one.
    ///   - showsDebt: a Debt account exists or anything was paid into one.
    static func columns(_ flows: PillarFlows, showsSaved: Bool, showsDebt: Bool) -> [WaterfallColumn] {
        var columns: [WaterfallColumn] = []
        var level = flows.income
        columns.append(WaterfallColumn(kind: .income, start: 0, end: level))

        // Money taken out of a Goal adds to what there was to use, so it
        // sits on top of income, before anything goes out. Placed after
        // Spent it read as another drop.
        if flows.savedOut > 0 {
            columns.append(WaterfallColumn(kind: .fromGoals, start: level, end: level + flows.savedOut))
            level += flows.savedOut
        }

        columns.append(WaterfallColumn(kind: .spent, start: level, end: level - flows.spent))
        level -= flows.spent

        if showsSaved || flows.savedIn > 0 {
            columns.append(WaterfallColumn(kind: .saved, start: level, end: level - flows.savedIn))
            level -= flows.savedIn
        }
        if showsDebt || flows.debtPaid > 0 {
            columns.append(WaterfallColumn(kind: .debtPaid, start: level, end: level - flows.debtPaid))
            level -= flows.debtPaid
        }
        // Left Over stands on zero, like Income: it's money you kept.
        columns.append(WaterfallColumn(kind: .leftOver, start: 0, end: level))
        return columns
    }
}

// MARK: - Rates

nonisolated struct RateRow: Identifiable, Hashable, Sendable {
    let kind: WaterfallKind
    /// Share of income, 0…1 (may exceed 1, or be negative for Left Over).
    let rate: Double
    /// Median of the same rate in earlier periods with income.
    let typical: Double?
    var id: WaterfallKind { kind }
}

nonisolated enum RatesBuilder {

    /// Spent, Saved, Debt payments and Left Over as shares of income. Saved
    /// and Debt appear only when they apply. Empty when there is no income.
    static func rows(_ flows: PillarFlows, baseline: [PillarFlows],
                     showsSaved: Bool, showsDebt: Bool) -> [RateRow] {
        guard flows.income > 0 else { return [] }

        func rate(_ value: Decimal, of income: Decimal) -> Double { value.double / income.double }
        func typical(_ value: (PillarFlows) -> Decimal) -> Double? {
            let rates = baseline.filter { $0.income > 0 }.map { rate(value($0), of: $0.income) }
            return rates.count >= 3 ? RobustStats.median(rates) : nil
        }

        var rows = [RateRow(kind: .spent, rate: rate(flows.spent, of: flows.income), typical: typical(\.spent))]
        if showsSaved || flows.savedNet != 0 {
            rows.append(RateRow(kind: .saved, rate: rate(flows.savedNet, of: flows.income), typical: typical(\.savedNet)))
        }
        if showsDebt || flows.debtPaid > 0 {
            rows.append(RateRow(kind: .debtPaid, rate: rate(flows.debtPaid, of: flows.income), typical: typical(\.debtPaid)))
        }
        rows.append(RateRow(kind: .leftOver, rate: rate(flows.leftOver, of: flows.income), typical: typical(\.leftOver)))
        return rows
    }

    /// The savings rate's typical range in earlier periods with income,
    /// for the one sentence the page says about saving.
    static func savingsRange(baseline: [PillarFlows]) -> RobustStats.Typical? {
        let rates = baseline.filter { $0.income > 0 }.map { $0.savedNet.double / $0.income.double }
        return RobustStats.typical(rates)
    }
}
