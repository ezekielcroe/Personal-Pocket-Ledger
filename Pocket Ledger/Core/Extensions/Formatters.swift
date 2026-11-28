//
//  Formatters.swift
//  Pocket Ledger
//
//  Created by Zhi Zheng Yeo on 17/1/26.
//


import Foundation

struct Formatters {
    /// Formats a date interval into a user-friendly string (e.g., "Jan 1 – Jan 31").
    static func formatInterval(_ interval: DateInterval) -> String {
            let calendar = Calendar.current
            let currentYear = calendar.component(.year, from: Date())
            let startYear = calendar.component(.year, from: interval.start)
            
            let formatter = DateFormatter()
            formatter.locale = Locale.current
            
            if startYear == currentYear {
                formatter.dateFormat = "MMM d"
            } else {
                formatter.dateFormat = "MMM d, yyyy"
            }
            
            let startStr = formatter.string(from: interval.start)
            // DateInterval.end is exclusive (the next period's first instant),
            // so show the last moment inside the period: "Nov 1 – Nov 30".
            let lastMoment = interval.end > interval.start ? interval.end.addingTimeInterval(-1) : interval.end
            let endStr = formatter.string(from: lastMoment)
            
            return "\(startStr) – \(endStr)"
        }
}

nonisolated extension String {
    /// A name as typed, without leading or trailing spaces and new lines.
    var trimmedName: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
