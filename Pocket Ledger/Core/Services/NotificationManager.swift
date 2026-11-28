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
    
    // MARK: - Scheduling (Private)
    
    private func scheduleNotification(for template: TransactionTemplate, schedule: ReminderSchedule, bookID: UUID) {
        let center = UNUserNotificationCenter.current()
        
        let content = UNMutableNotificationContent()
        content.title = "Record Transaction"
        content.body = "Time to record: \(template.name)"
        content.sound = .default
        
        content.userInfo = [
            "bookID": bookID.uuidString,
            "templateID": template.id.uuidString
        ]
        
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
        
        let identifier = Self.identifier(for: template.id, bookID: bookID)
        
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        
        center.add(request) { error in
            if let error = error {
                print("Error scheduling notification: \(error.localizedDescription)")
            }
        }
    }
    
    // MARK: - Purge & Reschedule (Nuclear cleanup — call on app launch)
    
    // MARK: - Incremental Update (for individual changes during a session)
    
    /// Diffs current notifications against the template list: removes stale
    /// ones, then schedules or replaces valid ones.
    /// Used when adding/editing/deleting a single template mid-session.
    func updateReminders(for templates: [TransactionTemplate], bookID: UUID) {
        let center = UNUserNotificationCenter.current()
        let currentBookPrefix = bookID.uuidString + "_"
        
        // Build the set of notification IDs that SHOULD exist
        let validIDs = Set(
            templates
                .filter { $0.reminderSchedule != nil }
                .map { Self.identifier(for: $0.id, bookID: bookID) }
        )
        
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
                    self.scheduleNotification(for: template, schedule: schedule, bookID: bookID)
                }
            }
        }
    }
    
    // MARK: - Single Removal (for quick cleanup on delete or toggle-off)
    
    func removeReminder(for templateID: UUID, bookID: UUID) {
        let identifier = Self.identifier(for: templateID, bookID: bookID)
        let center = UNUserNotificationCenter.current()
        
        // Remove both pending (future) and delivered (in tray) for this template
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
    }
}
