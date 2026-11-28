//
//  Haptics.swift
//  Pocket Ledger
//
//  The one place the app plays haptics, so the Haptic Feedback setting in
//  More applies everywhere.
//

import UIKit

enum Haptics {
    static let settingKey = "hapticsEnabled"

    private static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: settingKey) as? Bool ?? true
    }

    static func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        guard isEnabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(type)
    }

    static func selectionChanged() {
        guard isEnabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }
}
