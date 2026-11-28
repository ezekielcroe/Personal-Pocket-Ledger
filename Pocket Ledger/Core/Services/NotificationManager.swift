//
//  NotificationManager.swift
//  Pocket Ledger
//
//  Created by Zhi Zheng Yeo on 10/2/26.
//

import Foundation
import UserNotifications

class NotificationManager {
    static let shared = NotificationManager()
    
    // MARK: - Identifier Helper
    
    private static func identifier(for templateID: UUID, bookID: UUID) -> String {
        "\(bookID.uuidString)_\(templateID.uuidString)"
    }
    
    /// Identifier of a one-off reminder on the last day of a short month.
    private static func identifier(for templateID: UUID, bookID: UUID, fallback date: Date) -> String {
        let month = Calendar.current.dateComponents([.year, .month], from: date)
        return identifier(for: templateID, bookID: bookID) + "_\(month.year ?? 0)-\(month.month ?? 0)"
    }
    
    // MARK: - Short Months
    
    /// How many months ahead last-day reminders are scheduled. They're
    /// topped up whenever the book opens.
    nonisolated private static let fallbackMonthsAhead = 12
    
    /// For a monthly reminder on `day`, the times it should fire in the
    /// coming months that are too short to have that day: the last day of
    /// each such month. Empty for days 1–28.
    nonisolated static func shortMonthFallbacks(day: Int, hour: Int, minute: Int, after now: Date,
                                                months: Int = fallbackMonthsAhead,
                                                calendar: Calendar = .current) -> [Date] {
        guard day > 28,
              let thisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) else {
            return []
        }
        return (0..<months).compactMap { offset in
            guard let month = calendar.date(byAdding: .month, value: offset, to: thisMonth),
                  let length = calendar.range(of: .day, in: .month, for: month)?.count,
                  length < day else { return nil }
            var components = calendar.dateComponents([.year, .month], from: month)
            components.day = length
            components.hour = hour
            components.minute = minute
            guard let date = calendar.date(from: components), date > now else { return nil }
            return date
        }
    }
    
    /// Every notification identifier a template's reminder uses.
    private static func identifiers(for template: TransactionTemplate, bookID: UUID, now: Date) -> [String] {
        guard let schedule = template.reminderSchedule else { return [] }
        var ids = [identifier(for: template.id, bookID: bookID)]
        if schedule.frequency == .monthly, let day = schedule.dayOfMonth {
            ids += shortMonthFallbacks(day: day, hour: schedule.hour, minute: schedule.minute, after: now)
                .map { identifier(for: template.id, bookID: bookID, fallback: $0) }
        }
        return ids
    }
    
    // MARK: - Scheduling (Private)
    
    private func content(for template: TransactionTemplate, bookID: UUID) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = "Record Transaction"
        content.body = "Time to record: \(template.name)"
        content.sound = .default
        content.userInfo = [
            "bookID": bookID.uuidString,
            "templateID": template.id.uuidString
        ]
        return content
    }
    
    private func add(_ request: UNNotificationRequest) {
        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                print("Error scheduling notification: \(error.localizedDescription)")
            }
        }
    }
    
    private func scheduleNotification(for template: TransactionTemplate, schedule: ReminderSchedule, bookID: UUID, now: Date) {
        let content = content(for: template, bookID: bookID)
        
        var dateComponents = DateComponents()
        dateComponents.hour = schedule.hour
        dateComponents.minute = schedule.minute
        
        switch schedule.frequency {
        case .daily:
            break
        case .weekly:
            dateComponents.weekday = schedule.dayOfWeek
        case .monthly:
            dateComponents.day = schedule.dayOfMonth
        }
        
        let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)
        add(UNNotificationRequest(identifier: Self.identifier(for: template.id, bookID: bookID),
                                  content: content, trigger: trigger))
        
        // A repeating trigger for the 31st skips months without one, so
        // those months get a one-off reminder on their last day instead.
        if schedule.frequency == .monthly, let day = schedule.dayOfMonth {
            for date in Self.shortMonthFallbacks(day: day, hour: schedule.hour, minute: schedule.minute, after: now) {
                let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                add(UNNotificationRequest(identifier: Self.identifier(for: template.id, bookID: bookID, fallback: date),
                                          content: content, trigger: trigger))
            }
        }
    }
    
    // MARK: - Incremental Update (for individual changes during a session)
    
    /// Diffs current notifications against the template list: removes stale
    /// ones, then schedules or replaces valid ones.
    /// Used when adding/editing/deleting a single template mid-session.
    func updateReminders(for templates: [TransactionTemplate], bookID: UUID) {
        let center = UNUserNotificationCenter.current()
        let currentBookPrefix = bookID.uuidString + "_"
        
        // Build the set of notification IDs that SHOULD exist
        let now = Date()
        let validIDs = Set(templates.flatMap { Self.identifiers(for: $0, bookID: bookID, now: now) })
        
        center.getPendingNotificationRequests { [weak self] requests in
            guard let self else { return }
            
            // Remove notifications belonging to this book that are no longer valid
            let staleIDs = requests
                .map { $0.identifier }
                .filter { $0.hasPrefix(currentBookPrefix) && !validIDs.contains($0) }
            
            if !staleIDs.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: staleIDs)
            }
            
            // Schedule (or replace) all templates that have an active reminder.
            // center.add() with the same identifier replaces the old request.
            for template in templates {
                if let schedule = template.reminderSchedule {
                    self.scheduleNotification(for: template, schedule: schedule, bookID: bookID, now: now)
                }
            }
        }
    }
    
    // MARK: - Single Removal (for quick cleanup on delete or toggle-off)
    
    func removeReminder(for templateID: UUID, bookID: UUID) {
        let identifier = Self.identifier(for: templateID, bookID: bookID)
        let center = UNUserNotificationCenter.current()
        
        // Remove both pending (future) and delivered (in tray) for this
        // template, including any last-day-of-month reminders.
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
        center.getPendingNotificationRequests { requests in
            let fallbacks = requests.map(\.identifier).filter { $0.hasPrefix(identifier + "_") }
            center.removePendingNotificationRequests(withIdentifiers: fallbacks)
        }
    }
}
