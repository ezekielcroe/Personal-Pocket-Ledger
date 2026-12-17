//
//  PaceModel.swift
//  Pocket Ledger
//
//  "Am I on track?" for a period in progress. Spending is drawn as a
//  cumulative curve over the share of the period elapsed, so months of 28
//  to 31 days line up. Past periods give a typical band (25th–75th
//  percentile at each point) and a projection: spent so far plus the
//  25th–75th percentile of what past periods spent in the remainder.
//  One-offs are left out throughout.
//

import Foundation

nonisolated struct PaceResult: Sendable {
    struct BandPoint: Identifiable, Sendable {
        let share: Double
        let lower: Double
        let median: Double
        let upper: Double
        var id: Double { share }
    }

    struct LinePoint: Identifiable, Sendable {
        let share: Double
        let amount: Double
        var id: Double { share }
    }

    let band: [BandPoint]
    /// This period so far, ending at `shareNow`.
    let line: [LinePoint]
    let shareNow: Double
    let spentSoFar: Decimal
    let projectionLow: Decimal
    let projectionHigh: Decimal
    /// How many past periods the band is built from.
    let baselineCount: Int
}

nonisolated enum PaceModel {

    static let minimumBaseline = 3

    /// - Parameters:
    ///   - samples: points across the period (7 for a week, the days in a
    ///     month, 24 for a year).
    ///   - shareNow: how much of the current period has passed, 0…1.
    static func compute(current: PeriodIndex.Bucket, baseline: [PeriodIndex.Bucket],
                        shareNow: Double, samples: Int) -> PaceResult? {
        guard baseline.count >= minimumBaseline, samples > 0 else { return nil }
        let now = min(max(shareNow, 0), 1)
        let shares = (0...samples).map { Double($0) / Double(samples) }

        let pastCurves = baseline.map { cumulative(typicalSpending(in: $0), at: shares) }
        var band: [PaceResult.BandPoint] = []
        for (i, share) in shares.enumerated() {
            let values = pastCurves.map { $0[i] }
            guard let typical = RobustStats.typical(values, minimumCount: minimumBaseline) else { return nil }
            band.append(.init(share: share, lower: typical.lower, median: typical.median, upper: typical.upper))
        }

        let currentEntries = typicalSpending(in: current)
        let lineShares = shares.filter { $0 < now } + [now]
        let currentCurve = cumulative(currentEntries, at: lineShares)
        let line = zip(lineShares, currentCurve).map { PaceResult.LinePoint(share: $0, amount: $1) }
        let soFar = currentCurve.last ?? 0

        // What past periods spent after this point, as a range.
        let remaining = baseline.map { bucket -> Double in
            let entries = typicalSpending(in: bucket)
            let total = entries.reduce(0) { $0 + $1.amount }
            let before = entries.filter { $0.share <= now }.reduce(0) { $0 + $1.amount }
            return total - before
        }
        let low = RobustStats.percentile(remaining, 0.25) ?? 0
        let high = RobustStats.percentile(remaining, 0.75) ?? 0

        return PaceResult(band: band, line: line, shareNow: now,
                          spentSoFar: soFar.money,
                          projectionLow: (soFar + low).money,
                          projectionHigh: (soFar + high).money,
                          baselineCount: baseline.count)
    }

    private static func typicalSpending(in bucket: PeriodIndex.Bucket) -> [(share: Double, amount: Double)] {
        bucket.entries
            .filter { $0.roles.contains(.spending) && !$0.roles.contains(.oneOff) }
            .map { ($0.share, $0.tx.amount.double) }
    }

    /// Running totals at each share (entries are sorted by share).
    private static func cumulative(_ entries: [(share: Double, amount: Double)], at shares: [Double]) -> [Double] {
        var result: [Double] = []
        var index = 0, total = 0.0
        for share in shares {
            while index < entries.count, entries[index].share <= share {
                total += entries[index].amount
                index += 1
            }
            result.append(total)
        }
        return result
    }
}
