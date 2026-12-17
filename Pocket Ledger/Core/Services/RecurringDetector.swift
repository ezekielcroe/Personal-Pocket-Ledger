//
//  RecurringDetector.swift
//  Pocket Ledger
//
//  Bills & Subscriptions, found from history rather than set up by hand.
//  Spending is grouped by payee (the first Who, or an older remark's first
//  tag). A payee is recurring when, over its most recent payments:
//  - there are at least 3,
//  - the median gap fits a cadence (weekly 6–8 days, fortnightly 13–16,
//    monthly 26–35, yearly 350–380),
//  - the gaps vary little (coefficient of variation ≤ 0.25), and
//  - every amount is within ±15% of their median.
//

import Foundation

nonisolated enum Cadence: String, Hashable, Sendable {
    case weekly = "Weekly"
    case fortnightly = "Fortnightly"
    case monthly = "Monthly"
    case yearly = "Yearly"

    var days: ClosedRange<Double> {
        switch self {
        case .weekly:      return 6...8
        case .fortnightly: return 13...16
        case .monthly:     return 26...35
        case .yearly:      return 350...380
        }
    }

    /// Multiplier from one payment to a monthly equivalent.
    var perMonth: Double {
        switch self {
        case .weekly:      return 52.0 / 12
        case .fortnightly: return 26.0 / 12
        case .monthly:     return 1
        case .yearly:      return 1.0 / 12
        }
    }

    static func matching(medianGap: Double) -> Cadence? {
        [.weekly, .fortnightly, .monthly, .yearly].first { $0.days.contains(medianGap) }
    }
}

nonisolated struct RecurringBill: Identifiable, Hashable, Sendable {
    let payee: String
    let usualAmount: Decimal
    let cadence: Cadence
    let lastSeen: Date
    let nextExpected: Date
    /// The next date passed more than half a cycle ago.
    let isOverdue: Bool
    let transactionIDs: [UUID]
    var id: String { DetailFields.key(payee) }

    var monthlyEquivalent: Decimal { (usualAmount.double * cadence.perMonth).money }
}

nonisolated enum RecurringDetector {

    /// How many recent payments are checked, so a price change years ago
    /// doesn't hide a bill.
    static let window = 12

    /// - Parameter spending: regular outflows across all history (no
    ///   transfers or plugs).
    static func detect(_ spending: [Transaction], now: Date, calendar: Calendar = .current) -> [RecurringBill] {
        var byPayee: [String: (name: String, txs: [Transaction])] = [:]
        for tx in spending {
            guard let payee = DetailFields.payee(of: tx) else { continue }
            let key = DetailFields.key(payee)
            byPayee[key, default: (payee, [])].txs.append(tx)
        }

        var bills: [RecurringBill] = []
        for (_, group) in byPayee {
            let recent = Array(group.txs.sorted { $0.date < $1.date }.suffix(window))
            guard recent.count >= 3 else { continue }

            let gaps = zip(recent.dropFirst(), recent).map { later, earlier in
                later.date.timeIntervalSince(earlier.date) / 86_400
            }
            guard let medianGap = RobustStats.median(gaps),
                  let cadence = Cadence.matching(medianGap: medianGap) else { continue }
            let mean = gaps.reduce(0, +) / Double(gaps.count)
            let variance = gaps.reduce(0) { $0 + pow($1 - mean, 2) } / Double(gaps.count)
            guard mean > 0, variance.squareRoot() / mean <= 0.25 else { continue }

            let amounts = recent.map { $0.amount.double }
            guard let usual = RobustStats.median(amounts), usual > 0,
                  amounts.allSatisfy({ abs($0 - usual) <= 0.15 * usual }) else { continue }

            let last = recent.last!.date
            let next = calendar.date(byAdding: .second, value: Int(medianGap * 86_400), to: last) ?? last
            let overdueAfter = next.addingTimeInterval(medianGap * 86_400 / 2)
            // Long gone (three cycles past due) is treated as cancelled.
            guard now < next.addingTimeInterval(medianGap * 86_400 * 3) else { continue }

            bills.append(RecurringBill(payee: recent.last.flatMap(DetailFields.payee) ?? group.name,
                                       usualAmount: usual.money, cadence: cadence,
                                       lastSeen: last, nextExpected: next,
                                       isOverdue: now > overdueAfter,
                                       transactionIDs: recent.map(\.id)))
        }
        return bills.sorted { $0.nextExpected < $1.nextExpected }
    }

    /// The monthly cost of the bills still turning up.
    static func monthlyTotal(_ bills: [RecurringBill]) -> Decimal {
        bills.filter { !$0.isOverdue }.reduce(Decimal(0)) { $0 + $1.monthlyEquivalent }
    }
}
