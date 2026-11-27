//
//  CloudSyncController.swift
//  Pocket Ledger
//
//  The main-actor side of iCloud sync: the on/off switch and status the
//  Settings screen shows, and the bridge that writes changes from other
//  devices into the open book or into the files of the others.
//

import CloudKit
import Combine
import Foundation
import UIKit

@MainActor
final class CloudSyncController: ObservableObject {

    static let shared = CloudSyncController()

    enum Status: Equatable {
        case off
        case starting
        case syncing
        case upToDate
        case unavailable(String)
        case failed(String)
    }

    @Published private(set) var isEnabled: Bool
    @Published private(set) var status: Status = .off
    @Published private(set) var lastSyncDate: Date?

    private static let enabledKey = "iCloudSyncEnabled"
    private static let lastSyncKey = "iCloudLastSyncDate"

    private weak var accountStore: AccountStore?
    private weak var transactionStore: TransactionStore?
    private var engine: CloudSyncEngine?

    private init() {
        isEnabled = UserDefaults.standard.bool(forKey: Self.enabledKey)
        lastSyncDate = UserDefaults.standard.object(forKey: Self.lastSyncKey) as? Date
    }

    func attach(accountStore: AccountStore, transactionStore: TransactionStore) {
        self.accountStore = accountStore
        self.transactionStore = transactionStore
    }

    // MARK: - Switching On and Off

    /// Starts the engine if the user turned sync on earlier. Called once the
    /// books have loaded.
    func startIfEnabled() async {
        guard isEnabled, engine == nil else { return }
        // A launch in the background while the device is locked can't read
        // the encrypted books; sync starts on the next foreground launch.
        guard UIApplication.shared.isProtectedDataAvailable else { return }
        await startEngine()
    }

    /// Turns sync on. Returns a message to show if iCloud isn't usable.
    func enable() async -> String? {
        if let problem = await accountProblem() {
            status = .unavailable(problem)
            return problem
        }
        isEnabled = true
        UserDefaults.standard.set(true, forKey: Self.enabledKey)
        UIApplication.shared.registerForRemoteNotifications()
        await startEngine()
        return nil
    }

    /// Turns sync off. Data stays on this device and in iCloud. Turning it
    /// back on later merges the two again.
    func disable() async {
        isEnabled = false
        UserDefaults.standard.set(false, forKey: Self.enabledKey)
        await engine?.stop()
        engine = nil
        try? await StorageService.shared.delete(filename: CloudSyncEngine.stateFileName)
        status = .off
    }

    /// Removes this app's data from iCloud and turns sync off. Data on this
    /// device is kept.
    func deleteCloudData() async throws {
        let engine = await runningOrTemporaryEngine()
        try await engine.deleteAllCloudData()
        await disable()
    }

    func syncNow() {
        guard let engine else { return }
        Task { await engine.syncNow() }
    }

    /// Called when the app moves to the background.
    func flush() {
        guard let engine else { return }
        Task { await engine.flush() }
    }

    private func startEngine() async {
        status = .starting
        let engine = await CloudSyncEngine.make(controller: self)
        self.engine = engine
        await engine.start()
        if status == .starting { markSynced() }
    }

    private func runningOrTemporaryEngine() async -> CloudSyncEngine {
        if let engine { return engine }
        return await CloudSyncEngine.make(controller: self)
    }

    private func accountProblem() async -> String? {
        do {
            switch try await CKContainer(identifier: CloudSyncEngine.containerIdentifier).accountStatus() {
            case .available:
                return nil
            case .noAccount:
                return "Sign in to iCloud in the Settings app to sync your books."
            case .restricted:
                return "iCloud is restricted on this device, for example by Screen Time or a device profile."
            case .temporarilyUnavailable:
                return "iCloud is temporarily unavailable. Try again in a moment."
            default:
                return "Couldn't reach iCloud. Try again in a moment."
            }
        } catch {
            return error.localizedDescription
        }
    }

    // MARK: - Local Changes (from the stores)

    /// Tells sync that a book's files were written.
    func localDataChanged(bookID: UUID) {
        guard let engine else { return }
        Task { await engine.localDataChanged(bookID: bookID) }
    }

    func bookDeleted(_ bookID: UUID) {
        guard let engine else { return }
        Task { await engine.bookDeleted(bookID) }
    }

    // MARK: - Status (from the engine)

    func engineActivityChanged(isSyncing: Bool) {
        if isSyncing {
            if case .failed = status { return }
            status = .syncing
        } else {
            markSynced()
        }
    }

    func engineReportedError(_ message: String) {
        status = .failed(message)
    }

    func engineAccountUnavailable(_ message: String) {
        status = .unavailable(message)
    }

    private func markSynced() {
        status = .upToDate
        lastSyncDate = Date()
        UserDefaults.standard.set(lastSyncDate, forKey: Self.lastSyncKey)
    }

    // MARK: - Remote Changes (from the engine)

    /// Writes changes from another device into a book. Returns false if
    /// they couldn't be saved, so the engine fetches them again later.
    func applyRemoteChanges(_ changes: [RemoteChange], toBook bookID: UUID) async -> Bool {
        guard let accountStore, let transactionStore else { return false }

        if accountStore.activeBook?.id == bookID {
            var snapshot = accountStore.snapshotOfActiveBook(transactionStore: transactionStore)
            let before = snapshot
            snapshot.apply(changes)
            guard snapshot != before else { return true }
            accountStore.replaceActiveBookContents(with: snapshot, transactionStore: transactionStore)
            return await accountStore.persistActiveBook(transactionStore: transactionStore)
        }

        do {
            let book = try await accountStore.bookForIncomingChanges(bookID: bookID, changes: changes)
            var snapshot = try await BookFiles.load(book)
            snapshot.apply(changes)
            try await BookFiles.save(snapshot)
            if snapshot.book.name != book.name || snapshot.book.created != book.created {
                try await accountStore.updateBookInfo(snapshot.book)
            }
            return true
        } catch {
            return false
        }
    }

    func removeBookDeletedRemotely(_ bookID: UUID) async {
        guard let accountStore, let transactionStore else { return }
        await accountStore.removeBookLocally(bookID, transactionStore: transactionStore)
    }

    /// When sync is first turned on and iCloud already holds books from
    /// another device, a starter book this device made on first launch (and
    /// never used) is removed instead of uploaded next to the real ones.
    func removeUntouchedStarterBooks(cloudBookIDs: Set<UUID>) async {
        guard !cloudBookIDs.isEmpty, let accountStore, let transactionStore else { return }
        for book in accountStore.availableBooks where !cloudBookIDs.contains(book.id) {
            let snapshot: BookSnapshot
            if book.id == accountStore.activeBook?.id {
                snapshot = accountStore.snapshotOfActiveBook(transactionStore: transactionStore)
            } else if let loaded = try? await BookFiles.load(book) {
                snapshot = loaded
            } else {
                continue
            }
            if snapshot.isUntouchedStarterBook {
                await accountStore.removeBookLocally(book.id, transactionStore: transactionStore)
            }
        }
    }
}
