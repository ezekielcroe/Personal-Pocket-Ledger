//
//  SaveFailureReporter.swift
//  Pocket Ledger
//
//  Saves happen in the background a moment after each edit. If one fails
//  (for example because the device is full), the user needs to know: until
//  then, their changes exist only in memory.
//

import Combine
import Foundation

@MainActor
final class SaveFailureReporter: ObservableObject {
    static let shared = SaveFailureReporter()

    /// The message to show, or nil when there's nothing to report.
    @Published var message: String?

    func report(_ error: Error, saving what: String) {
        // One alert at a time; later failures usually share the cause.
        guard message == nil else { return }
        message = "Pocket Ledger couldn't save your \(what) (\(error.localizedDescription)). Your changes are still on screen; free up some storage and they'll be saved with your next edit."
    }
}
