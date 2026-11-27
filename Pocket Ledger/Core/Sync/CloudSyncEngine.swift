//
//  CloudSyncEngine.swift
//  Pocket Ledger
//
//  Keeps the books on disk in step with the user's private CloudKit
//  database, using CKSyncEngine.
//
//  The local JSON files stay the source of truth, so the app works the same
//  offline. Instead of every edit reporting what it changed, the engine
//  compares each saved book with what the server is known to hold (see
//  SyncDiff) and queues the difference. Changes from other devices are
//  written back into the books through CloudSyncController.
//

import CloudKit
import Foundation

/// Everything the engine needs to remember between launches.
nonisolated struct CloudSyncState: Codable, Sendable {
    var engineState: CKSyncEngine.State.Serialization?
    /// Books whose zone exists on the server, or is queued to be created.
    var knownZones: Set<UUID> = []
    /// False until this device has merged with iCloud once.
    var hasCompletedInitialSync = false
    /// Per book, per record name.
    var books: [UUID: [String: RecordSyncMeta]] = [:]
}

actor CloudSyncEngine: CKSyncEngineDelegate {

    static let containerIdentifier = "iCloud.GeekyZeke.Pocket-Ledger"
    static let stateFileName = "cloud_sync_state.plist"
    private static let payloadKey = "payload"
    private static let modifiedAtKey = "modifiedAt"
    private static let zonePrefix = "book-"

    private let database: CKDatabase
    private weak var controller: CloudSyncController?
    private var syncEngine: CKSyncEngine?
    private var state: CloudSyncState

    /// Encoded payloads per book from the last disk read, reused while
    /// building upload batches.
    private var payloadCache: [UUID: [String: SyncPayload]] = [:]
    private var booksAwaitingDiff: Set<UUID> = []
    private var diffTask: Task<Void, Never>?
    private var persistTask: Task<Void, Never>?
    /// Set when a remote change couldn't be written to disk (for example
    /// while the device is locked). Saving sync state after that would
    /// record changes as received that never reached the books, so it stops
    /// until the next launch, which then fetches them again.
    private var stateWritesSuspended = false

    // MARK: - Lifecycle

    private init(controller: CloudSyncController, state: CloudSyncState) {
        self.database = CKContainer(identifier: Self.containerIdentifier).privateCloudDatabase
        self.controller = controller
        self.state = state
    }

    static func make(controller: CloudSyncController) async -> CloudSyncEngine {
        CloudSyncEngine(controller: controller, state: await loadState() ?? CloudSyncState())
    }

    /// Starts syncing. The first time, it fetches everything before
    /// uploading, so data already in iCloud wins over this device's copy.
    func start() async {
        makeSyncEngine()
        if state.hasCompletedInitialSync {
            await fetchChanges()
            await diffAllBooks()
        } else {
            await performInitialSync()
        }
    }

    func stop() async {
        diffTask?.cancel()
        persistTask?.cancel()
        await persistNow()
        syncEngine = nil
    }

    /// Fetches, then sends anything waiting.
    func syncNow() async {
        await fetchChanges()
        await runPendingDiffs()
        guard let syncEngine else { return }
        do {
            try await syncEngine.sendChanges()
        } catch {
            await report(error)
        }
    }

    /// Writes sync state now rather than after the usual delay. Called when
    /// the app moves to the background.
    func flush() async {
        persistTask?.cancel()
        await runPendingDiffs()
        await persistNow()
    }

    /// Deletes every book zone from the user's iCloud. Local data is kept.
    func deleteAllCloudData() async throws {
        let zones = try await database.allRecordZones()
        let bookZones = zones.map(\.zoneID).filter { Self.bookID(for: $0) != nil }
        if !bookZones.isEmpty {
            _ = try await database.modifyRecordZones(saving: [], deleting: bookZones)
        }
        state = CloudSyncState()
        payloadCache = [:]
    }

    private func makeSyncEngine() {
        var configuration = CKSyncEngine.Configuration(database: database,
                                                       stateSerialization: state.engineState,
                                                       delegate: self)
        configuration.automaticallySync = true
        syncEngine = CKSyncEngine(configuration)
    }

    private func performInitialSync() async {
        do {
            try await syncEngine?.fetchChanges()
        } catch {
            // Try again on the next launch or "Sync Now".
            await report(error)
            return
        }
        // Zones learned from the fetch are books that already exist in iCloud.
        await controller?.removeUntouchedStarterBooks(cloudBookIDs: state.knownZones)
        await diffAllBooks()
        state.hasCompletedInitialSync = true
        schedulePersist()
    }

    private func fetchChanges() async {
        guard let syncEngine else { return }
        do {
            try await syncEngine.fetchChanges()
        } catch {
            await report(error)
        }
    }

    // MARK: - Local Changes

    /// Called after a book's files are written. Waits a moment so the two
    /// files saved by one edit are compared once.
    func localDataChanged(bookID: UUID) {
        booksAwaitingDiff.insert(bookID)
        diffTask?.cancel()
        diffTask = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            await runPendingDiffs()
        }
    }

    func bookDeleted(_ bookID: UUID) {
        let zoneID = Self.zoneID(for: bookID)
        if let syncEngine {
            let queued = syncEngine.state.pendingRecordZoneChanges.filter { Self.recordID(of: $0)?.zoneID == zoneID }
            syncEngine.state.remove(pendingRecordZoneChanges: queued)
            if state.knownZones.contains(bookID) {
                syncEngine.state.add(pendingDatabaseChanges: [.deleteZone(zoneID)])
            }
        }
        state.knownZones.remove(bookID)
        state.books[bookID] = nil
        payloadCache[bookID] = nil
        booksAwaitingDiff.remove(bookID)
        schedulePersist()
    }

    private func runPendingDiffs() async {
        let bookIDs = booksAwaitingDiff
        booksAwaitingDiff = []
        for bookID in bookIDs {
            await diff(bookID: bookID)
        }
    }

    private func diffAllBooks() async {
        guard let index = await BookFiles.loadIndex() else { return }
        for book in index.books {
            await diff(bookID: book.id, index: index)
        }
    }

    private func diff(bookID: UUID, index: BookIndex? = nil) async {
        guard let syncEngine else { return }
        let loadedIndex: BookIndex?
        if let index {
            loadedIndex = index
        } else {
            loadedIndex = await BookFiles.loadIndex()
        }
        guard let book = loadedIndex?.books.first(where: { $0.id == bookID }),
              let payloads = await loadPayloads(for: book) else { return }

        let zoneID = Self.zoneID(for: bookID)
        if !state.knownZones.contains(bookID) {
            syncEngine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: zoneID))])
            state.knownZones.insert(bookID)
        }

        let diff = SyncDiff.compute(payloads: payloads, metas: state.books[bookID] ?? [:])
        state.books[bookID] = diff.metas
        guard !diff.isEmpty else { return }

        let saves = diff.recordsToSave.map { CKRecord.ID(recordName: $0, zoneID: zoneID) }
        let deletes = diff.recordsToDelete.map { CKRecord.ID(recordName: $0, zoneID: zoneID) }
        let cancels = diff.savesToCancel.map { CKRecord.ID(recordName: $0, zoneID: zoneID) }

        syncEngine.state.remove(pendingRecordZoneChanges: saves.map { .deleteRecord($0) } + cancels.map { .saveRecord($0) })
        syncEngine.state.add(pendingRecordZoneChanges: saves.map { .saveRecord($0) } + deletes.map { .deleteRecord($0) })
        schedulePersist()
    }

    private func loadPayloads(for book: BookMetadata) async -> [String: SyncPayload]? {
        guard let snapshot = try? await BookFiles.load(book),
              let payloads = try? snapshot.payloads() else { return nil }
        payloadCache[book.id] = payloads
        return payloads
    }

    private func cachedPayloads(for bookID: UUID) async -> [String: SyncPayload]? {
        if let cached = payloadCache[bookID] { return cached }
        guard let book = await BookFiles.loadIndex()?.books.first(where: { $0.id == bookID }) else { return nil }
        return await loadPayloads(for: book)
    }

    // MARK: - CKSyncEngineDelegate

    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        switch event {
        case .stateUpdate(let update):
            state.engineState = update.stateSerialization
            schedulePersist()
        case .accountChange(let change):
            await handleAccountChange(change)
        case .fetchedDatabaseChanges(let changes):
            await handleFetchedDatabaseChanges(changes)
        case .fetchedRecordZoneChanges(let changes):
            await handleFetchedRecordZoneChanges(changes)
        case .sentDatabaseChanges(let changes):
            await handleSentDatabaseChanges(changes)
        case .sentRecordZoneChanges(let changes):
            await handleSentRecordZoneChanges(changes)
        case .willFetchChanges, .willSendChanges:
            await controller?.engineActivityChanged(isSyncing: true)
        case .didFetchChanges, .didSendChanges:
            await controller?.engineActivityChanged(isSyncing: false)
        default:
            break
        }
    }

    func nextRecordZoneChangeBatch(_ context: CKSyncEngine.SendChangesContext,
                                   syncEngine: CKSyncEngine) async -> CKSyncEngine.RecordZoneChangeBatch? {
        let scope = context.options.scope
        let changes = syncEngine.state.pendingRecordZoneChanges.filter { scope.contains($0) }
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: changes) { recordID in
            await self.recordToSave(recordID)
        }
    }

    private func recordToSave(_ recordID: CKRecord.ID) async -> CKRecord? {
        guard let bookID = Self.bookID(for: recordID.zoneID),
              let payload = await cachedPayloads(for: bookID)?[recordID.recordName] else {
            // Gone locally since it was queued; a later diff queues the delete.
            syncEngine?.state.remove(pendingRecordZoneChanges: [.saveRecord(recordID)])
            return nil
        }
        let meta = state.books[bookID]?[recordID.recordName]
        let record = meta?.systemFields.flatMap(Self.record(fromSystemFields:))
            ?? CKRecord(recordType: payload.type.rawValue, recordID: recordID)
        record.encryptedValues[Self.payloadKey] = payload.data
        record[Self.modifiedAtKey] = meta?.localModifiedAt ?? Date()
        return record
    }

    // MARK: - Fetched Changes

    private func handleFetchedDatabaseChanges(_ changes: CKSyncEngine.Event.FetchedDatabaseChanges) async {
        for modification in changes.modifications {
            if let bookID = Self.bookID(for: modification.zoneID) {
                state.knownZones.insert(bookID)
            }
        }
        for deletion in changes.deletions {
            guard let bookID = Self.bookID(for: deletion.zoneID) else { continue }
            payloadCache[bookID] = nil
            switch deletion.reason {
            case .encryptedDataReset:
                // The user reset their iCloud encryption keys and the
                // server copy is unreadable. Upload this device's copy again.
                state.books[bookID] = [:]
                state.knownZones.remove(bookID)
                booksAwaitingDiff.insert(bookID)
            default:
                state.books[bookID] = nil
                state.knownZones.remove(bookID)
                await controller?.removeBookDeletedRemotely(bookID)
            }
        }
        await runPendingDiffs()
        schedulePersist()
    }

    private func handleFetchedRecordZoneChanges(_ changes: CKSyncEngine.Event.FetchedRecordZoneChanges) async {
        var changesByBook: [UUID: [RemoteChange]] = [:]
        var metasByBook: [UUID: [String: RecordSyncMeta?]] = [:]
        var savesToCancel: [CKRecord.ID] = []

        for modification in changes.modifications {
            let record = modification.record
            let name = record.recordID.recordName
            guard let bookID = Self.bookID(for: record.recordID.zoneID),
                  let (type, _) = SyncCoding.parse(recordName: name),
                  let data = record.encryptedValues[Self.payloadKey] as? Data else { continue }

            state.knownZones.insert(bookID)
            var meta = state.books[bookID]?[name] ?? RecordSyncMeta()
            meta.systemFields = Self.systemFields(of: record)
            let hash = SyncCoding.hash(data)

            if meta.confirmedHash == hash && meta.pendingHash == nil {
                // This device's own upload coming back. Nothing to apply.
                state.books[bookID, default: [:]][name] = meta
                continue
            }

            let remoteModified = record[Self.modifiedAtKey] as? Date ?? .distantPast
            if meta.pendingHash != nil, let localModified = meta.localModifiedAt, localModified > remoteModified {
                // Both sides changed and this device's edit is newer. Keep it;
                // the queued upload now carries the server's latest change tag.
                state.books[bookID, default: [:]][name] = meta
                continue
            }

            meta.confirmedHash = hash
            meta.pendingHash = nil
            meta.localModifiedAt = nil
            changesByBook[bookID, default: []].append(.upsert(type, data))
            metasByBook[bookID, default: [:]][name] = meta
            savesToCancel.append(record.recordID)
        }

        for deletion in changes.deletions {
            let name = deletion.recordID.recordName
            guard let bookID = Self.bookID(for: deletion.recordID.zoneID),
                  let (type, id) = SyncCoding.parse(recordName: name),
                  let id else { continue }
            changesByBook[bookID, default: []].append(.delete(type, id))
            metasByBook[bookID, default: [:]][name] = .some(nil)
            savesToCancel.append(deletion.recordID)
        }

        for (bookID, bookChanges) in changesByBook {
            payloadCache[bookID] = nil
            let applied = await controller?.applyRemoteChanges(bookChanges, toBook: bookID) ?? false
            guard applied else {
                stateWritesSuspended = true
                continue
            }
            for (name, meta) in metasByBook[bookID] ?? [:] {
                state.books[bookID, default: [:]][name] = meta
            }
        }

        syncEngine?.state.remove(pendingRecordZoneChanges: savesToCancel.map { .saveRecord($0) })
        schedulePersist()
    }

    // MARK: - Sent Changes

    private func handleSentDatabaseChanges(_ changes: CKSyncEngine.Event.SentDatabaseChanges) async {
        for zone in changes.savedZones {
            if let bookID = Self.bookID(for: zone.zoneID) { state.knownZones.insert(bookID) }
        }
        for failure in changes.failedZoneSaves {
            await report(failure.error)
        }
        schedulePersist()
    }

    private func handleSentRecordZoneChanges(_ changes: CKSyncEngine.Event.SentRecordZoneChanges) async {
        for record in changes.savedRecords {
            let name = record.recordID.recordName
            guard let bookID = Self.bookID(for: record.recordID.zoneID) else { continue }
            var meta = state.books[bookID]?[name] ?? RecordSyncMeta()
            meta.systemFields = Self.systemFields(of: record)
            if let data = record.encryptedValues[Self.payloadKey] as? Data {
                let hash = SyncCoding.hash(data)
                meta.confirmedHash = hash
                if meta.pendingHash == hash {
                    meta.pendingHash = nil
                    meta.localModifiedAt = nil
                }
            }
            state.books[bookID, default: [:]][name] = meta
        }

        for failure in changes.failedRecordSaves {
            await handleFailedSave(record: failure.record, error: failure.error)
        }

        for recordID in changes.deletedRecordIDs {
            if let bookID = Self.bookID(for: recordID.zoneID) {
                state.books[bookID]?[recordID.recordName] = nil
            }
        }

        for (recordID, error) in changes.failedRecordDeletes {
            guard let bookID = Self.bookID(for: recordID.zoneID) else { continue }
            switch error.code {
            case .unknownItem, .zoneNotFound:
                state.books[bookID]?[recordID.recordName] = nil
            default:
                await report(error)
            }
        }
        schedulePersist()
    }

    private func handleFailedSave(record: CKRecord, error: CKError) async {
        let recordID = record.recordID
        let name = recordID.recordName
        guard let bookID = Self.bookID(for: recordID.zoneID) else { return }
        var meta = state.books[bookID]?[name] ?? RecordSyncMeta()

        switch error.code {
        case .serverRecordChanged:
            guard let serverRecord = error.serverRecord else { return }
            meta.systemFields = Self.systemFields(of: serverRecord)
            let remoteModified = serverRecord[Self.modifiedAtKey] as? Date ?? .distantPast
            if let localModified = meta.localModifiedAt, localModified >= remoteModified {
                // This device's edit is newer: send it again on the new change tag.
                state.books[bookID, default: [:]][name] = meta
                syncEngine?.state.add(pendingRecordZoneChanges: [.saveRecord(recordID)])
            } else if let data = serverRecord.encryptedValues[Self.payloadKey] as? Data,
                      let (type, _) = SyncCoding.parse(recordName: name) {
                // The other device's edit is newer: take it.
                payloadCache[bookID] = nil
                if await controller?.applyRemoteChanges([.upsert(type, data)], toBook: bookID) == true {
                    meta.confirmedHash = SyncCoding.hash(data)
                    meta.pendingHash = nil
                    meta.localModifiedAt = nil
                    state.books[bookID, default: [:]][name] = meta
                } else {
                    stateWritesSuspended = true
                }
            }

        case .zoneNotFound:
            meta.systemFields = nil
            state.books[bookID, default: [:]][name] = meta
            state.knownZones.insert(bookID)
            syncEngine?.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: recordID.zoneID))])
            syncEngine?.state.add(pendingRecordZoneChanges: [.saveRecord(recordID)])

        case .unknownItem:
            // Deleted on the server while edited here. The edit wins.
            meta.systemFields = nil
            state.books[bookID, default: [:]][name] = meta
            syncEngine?.state.add(pendingRecordZoneChanges: [.saveRecord(recordID)])

        case .networkFailure, .networkUnavailable, .zoneBusy, .serviceUnavailable,
             .notAuthenticated, .operationCancelled, .requestRateLimited:
            break // CKSyncEngine retries these itself.

        default:
            await report(error)
        }
    }

    // MARK: - Account Changes

    private func handleAccountChange(_ change: CKSyncEngine.Event.AccountChange) async {
        switch change.changeType {
        case .signIn:
            break
        case .signOut:
            await resetForNewAccount(startAgain: false)
            await controller?.engineAccountUnavailable("Signed out of iCloud. Your data stays on this device.")
        case .switchAccounts:
            await resetForNewAccount(startAgain: true)
        @unknown default:
            break
        }
    }

    /// Forgets everything known about the old account's server data and
    /// starts again. Local data is untouched.
    private func resetForNewAccount(startAgain: Bool) async {
        state = CloudSyncState()
        payloadCache = [:]
        await persistNow()
        syncEngine = nil
        if startAgain {
            Task { await self.start() }
        }
    }

    // MARK: - Persistence

    private func schedulePersist() {
        persistTask?.cancel()
        persistTask = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            await persistNow()
        }
    }

    private func persistNow() async {
        guard !stateWritesSuspended else { return }
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        guard let data = try? encoder.encode(state) else { return }
        try? await StorageService.shared.saveData(data, to: Self.stateFileName)
    }

    private static func loadState() async -> CloudSyncState? {
        guard let data = try? await StorageService.shared.loadData(from: stateFileName) else { return nil }
        return try? PropertyListDecoder().decode(CloudSyncState.self, from: data)
    }

    private func report(_ error: Error) async {
        await controller?.engineReportedError(Self.message(for: error))
    }

    private static func message(for error: Error) -> String {
        guard let ckError = error as? CKError else { return error.localizedDescription }
        switch ckError.code {
        case .quotaExceeded:
            return "Your iCloud storage is full. Changes stay on this device until there's space."
        case .notAuthenticated:
            return "Sign in to iCloud in Settings to sync."
        case .networkUnavailable, .networkFailure:
            return "No connection. Changes will sync when you're back online."
        default:
            return ckError.localizedDescription
        }
    }

    // MARK: - Helpers

    static func zoneID(for bookID: UUID) -> CKRecordZone.ID {
        CKRecordZone.ID(zoneName: zonePrefix + bookID.uuidString, ownerName: CKCurrentUserDefaultName)
    }

    static func bookID(for zoneID: CKRecordZone.ID) -> UUID? {
        guard zoneID.zoneName.hasPrefix(zonePrefix) else { return nil }
        return UUID(uuidString: String(zoneID.zoneName.dropFirst(zonePrefix.count)))
    }

    private static func recordID(of change: CKSyncEngine.PendingRecordZoneChange) -> CKRecord.ID? {
        switch change {
        case .saveRecord(let id), .deleteRecord(let id): return id
        @unknown default: return nil
        }
    }

    private static func systemFields(of record: CKRecord) -> Data {
        let coder = NSKeyedArchiver(requiringSecureCoding: true)
        record.encodeSystemFields(with: coder)
        coder.finishEncoding()
        return coder.encodedData
    }

    private static func record(fromSystemFields data: Data) -> CKRecord? {
        guard let coder = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
        coder.requiresSecureCoding = true
        defer { coder.finishDecoding() }
        return CKRecord(coder: coder)
    }
}
