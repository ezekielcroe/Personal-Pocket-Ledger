//
//  RobustStats.swift
//  Pocket Ledger
//
//  Small-sample, outlier-resistant statistics for Insights. Histories are
//  short (often under two years of 50–300 transactions a month), so every
//  measure is descriptive: medians and percentiles rather than means and
//  standard deviations.
//

import Foundation

nonisolated enum RobustStats {

    /// MAD × this estimates the standard deviation of normal data.
    static let madScale = 1.4826

    static func median(_ values: [Double]) -> Double? {
        percentile(values, 0.5)
    }

    /// The `p`-th quantile (0…1) with linear interpolation between ranks.
    static func percentile(_ values: [Double], _ p: Double) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let rank = min(max(p, 0), 1) * Double(sorted.count - 1)
        let lower = Int(rank.rounded(.down))
        let upper = min(lower + 1, sorted.count - 1)
        let fraction = rank - Double(lower)
        return sorted[lower] + (sorted[upper] - sorted[lower]) * fraction
    }

    /// Median absolute deviation from the median.
    static func mad(_ values: [Double]) -> Double? {
        guard let m = median(values) else { return nil }
        return median(values.map { abs($0 - m) })
    }

    /// The typical value and range of a baseline.
    struct Typical: Equatable, Sendable {
        let median: Double
        let lower: Double   // 25th percentile
        let upper: Double   // 75th percentile
    }

    /// Median and 25th–75th percentiles, or nil below `minimumCount`.
    static func typical(_ values: [Double], minimumCount: Int = 3) -> Typical? {
        guard values.count >= minimumCount,
              let m = median(values), let lo = percentile(values, 0.25), let hi = percentile(values, 0.75)
        else { return nil }
        return Typical(median: m, lower: lo, upper: hi)
    }

    /// Robust z-score: (value − median) ÷ (1.4826 × MAD). The scale is
    /// floored at the larger of 10% of the median and `minimumScale`, so a
    /// steady baseline (MAD of zero) can't produce an infinite score.
    static func robustZ(_ value: Double, baseline: [Double], minimumScale: Double) -> Double? {
        guard let m = median(baseline), let spread = mad(baseline) else { return nil }
        let scale = max(madScale * spread, 0.1 * abs(m), minimumScale)
        return (value - m) / scale
    }

    /// Theil–Sen slope: the median of the slopes between every pair of
    /// points, and the share of those slopes with the same sign as it.
    static func theilSen(_ ys: [Double]) -> (slope: Double, agreement: Double)? {
        guard ys.count >= 2 else { return nil }
        var slopes: [Double] = []
        slopes.reserveCapacity(ys.count * (ys.count - 1) / 2)
        for i in 0..<ys.count {
            for j in (i + 1)..<ys.count {
                slopes.append((ys[j] - ys[i]) / Double(j - i))
            }
        }
        guard let slope = median(slopes) else { return nil }
        let sign = slope.sign
        let agreeing = slope == 0 ? 0 : slopes.filter { $0 != 0 && $0.sign == sign }.count
        return (slope, Double(agreeing) / Double(slopes.count))
    }
}

// MARK: - Decimal bridging

extension Decimal {
    nonisolated var double: Double { NSDecimalNumber(decimal: self).doubleValue }
}

extension Double {
    /// Rounded to cents, as a Decimal for display.
    nonisolated var money: Decimal {
        var value = Decimal(self)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, 2, .plain)
        return rounded
    }
}
