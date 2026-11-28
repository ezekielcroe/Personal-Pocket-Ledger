//
//  Formatters.swift
//  Pocket Ledger
//
//  Created by Zhi Zheng Yeo on 17/1/26.
//


import Foundation

/// Formatters shared across the app. Creating a formatter is slow, so
/// screens use these instead of making one on every redraw. Formatting
/// with them is thread-safe (Foundation marks them Sendable).
nonisolated enum Formatters {
    /// "November"
    static let monthName: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("MMMM")
        return formatter
    }()

    /// "2026-11": a stable key, the same in every locale.
    static let yearMonthKey: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM"
        return formatter
    }()

    /// "Nov 28, 2026"
    static let mediumDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()

    private static let dayMonth: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("MMM d")
        return formatter
    }()

    private static let dayMonthYear: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("MMM d, yyyy")
        return formatter
    }()

    private static let plainAmountFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter
    }()

    /// A Decimal as an editable string with two decimals and a "." point,
    /// e.g. 5.2 → "5.20". MathParser reads "." in every locale.
    static func plainAmount(_ amount: Decimal) -> String {
        plainAmountFormatter.string(from: amount as NSDecimalNumber) ?? "\(amount)"
    }

    /// Formats a date interval into a user-friendly string (e.g., "Jan 1 – Jan 31").
    static func formatInterval(_ interval: DateInterval) -> String {
        let calendar = Calendar.current
        let sameYear = calendar.component(.year, from: interval.start) == calendar.component(.year, from: Date())
        let formatter = sameYear ? dayMonth : dayMonthYear
        // DateInterval.end is exclusive (the next period's first instant),
        // so show the last moment inside the period: "Nov 1 – Nov 30".
        let lastMoment = interval.end > interval.start ? interval.end.addingTimeInterval(-1) : interval.end
        return "\(formatter.string(from: interval.start)) – \(formatter.string(from: lastMoment))"
    }
}

nonisolated extension String {
    /// A name as typed, without leading or trailing spaces and new lines.
    var trimmedName: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
