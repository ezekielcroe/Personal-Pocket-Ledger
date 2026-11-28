//
//  ReminderTests.swift
//  Pocket LedgerTests
//
//  Monthly reminders on days some months don't have.
//

import XCTest
@testable import Pocket_Ledger

final class ReminderTests: XCTestCase {

    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    func testThe31stFallsBackToTheLastDayOfShortMonths() {
        let dates = NotificationManager.shortMonthFallbacks(day: 31, hour: 9, minute: 0,
                                                            after: date(2026, 11, 28), calendar: calendar)
        let days = dates.map { calendar.dateComponents([.month, .day], from: $0) }.map { "\($0.month!)/\($0.day!)" }
        // Nov 2026 → Oct 2027: the months without a 31st.
        XCTAssertEqual(days, ["11/30", "2/28", "4/30", "6/30", "9/30"])
        XCTAssertEqual(calendar.component(.hour, from: dates[0]), 9)
    }

    func testThe29thOnlyNeedsFebruaryOutsideLeapYears() {
        let dates = NotificationManager.shortMonthFallbacks(day: 29, hour: 8, minute: 30,
                                                            after: date(2027, 1, 1), months: 24, calendar: calendar)
        XCTAssertEqual(dates, [date(2027, 2, 28).addingTimeInterval(8 * 3600 + 1800)], "2028 is a leap year")
    }

    func testOrdinaryDaysNeedNoFallback() {
        XCTAssertTrue(NotificationManager.shortMonthFallbacks(day: 28, hour: 9, minute: 0, after: Date()).isEmpty)
    }

    func testAPassedFallbackThisMonthIsSkipped() {
        let dates = NotificationManager.shortMonthFallbacks(day: 31, hour: 9, minute: 0,
                                                            after: date(2026, 11, 30, 10), months: 1, calendar: calendar)
        XCTAssertTrue(dates.isEmpty)
    }
}
