//
//  BackupService.swift
//  Pocket Ledger
//
//  JSON backups: the file format (one or many books), reading older
//  single-book backups, and automatic dated backups kept on the device or
//  in iCloud Drive.
//

import Foundation

// MARK: - File Format

/// A backup of one or more books.
nonisolated struct BackupArchive: Codable, Sendable {
    static let currentFormat = 2

    var format = BackupArchive.currentFormat
    var exportedAt: Date
    var books: [ArchivedBook]
}

nonisolated struct ArchivedBook: Codable, Identifiable, Sendable {
    var book: BookMetadata
    var data: SavedData
    var id: UUID { book.id }
}

/// What a backup file turned out to contain.
nonisolated struct BackupContents: Sendable {
    var exportedAt: Date?
    var books: [ArchivedBook]
    /// Files from before multi-book backups hold one book and no book ID.
    var isSingleBookLegacyFile: Bool
}

nonisolated enum BackupCoding {
    static func encode(_ archive: BackupArchive) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(archive)
    }

    /// Reads either format.
    static func decode(_ data: Data) throws -> BackupContents {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if let archive = try? decoder.decode(BackupArchive.self, from: data) {
            return BackupContents(exportedAt: archive.exportedAt, books: archive.books, isSingleBookLegacyFile: false)
        }
        let legacy = try decoder.decode(SavedData.self, from: data)
        let book = ArchivedBook(book: BookMetadata(name: "Restored Book"), data: legacy)
        return BackupContents(exportedAt: nil, books: [book], isSingleBookLegacyFile: true)
    }
}

// MARK: - Automatic Backups

nonisolated enum BackupFrequency: String, CaseIterable, Identifiable, Sendable {
    case off, daily, weekly
    var id: String { rawValue }

    var title: String {
        switch self {
        case .off:    return "Off"
        case .daily:  return "Daily"
        case .weekly: return "Weekly"
        }
    }

    var interval: TimeInterval? {
        switch self {
        case .off:    return nil
        case .daily:  return 60 * 60 * 24
        case .weekly: return 60 * 60 * 24 * 7
        }
    }
}

nonisolated enum BackupLocation: String, CaseIterable, Identifiable, Sendable {
    case device, iCloudDrive
    var id: String { rawValue }

    var title: String {
        switch self {
        case .device:      return "On This Device"
        case .iCloudDrive: return "iCloud Drive"
        }
    }
}

nonisolated struct BackupFile: Identifiable, Hashable, Sendable {
    let url: URL
    let date: Date
    let size: Int64
    /// False for an iCloud Drive file not yet downloaded to this device.
    let isDownloaded: Bool
    var id: URL { url }
}

/// Settings keys, shared by the Backups screen and the service.
nonisolated enum BackupSettings {
    static let frequencyKey = "autoBackupFrequency"
    static let locationKey = "autoBackupLocation"
    static let keepCountKey = "autoBackupKeepCount"
    /// Seconds since the reference date, so @AppStorage can read it.
    static let lastBackupKey = "autoBackupLastDate"
    static let defaultKeepCount = 10
}

actor BackupService {
    static let shared = BackupService()

    private let fileManager = FileManager.default
    private static let filePrefix = "Pocket Ledger Backup "

    // MARK: Locations

    /// The backup folder, created if needed. Nil for iCloud Drive when the
    /// user isn't signed in or has iCloud Drive off for this app.
    func directory(for location: BackupLocation) -> URL? {
        let base: URL?
        switch location {
        case .device:
            base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        case .iCloudDrive:
            // Slow the first time; this actor keeps it off the main thread.
            base = fileManager.url(forUbiquityContainerIdentifier: nil)?.appendingPathComponent("Documents")
        }
        guard let folder = base?.appendingPathComponent("Backups", isDirectory: true) else { return nil }
        try? fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    func isAvailable(_ location: BackupLocation) -> Bool {
        directory(for: location) != nil
    }

    // MARK: Writing

    /// Writes a dated backup and removes the oldest beyond `keep`.
    @discardableResult
    func writeBackup(_ archive: BackupArchive, to location: BackupLocation, keep: Int) throws -> URL {
        guard let folder = directory(for: location) else { throw BackupError.locationUnavailable }
        let data = try BackupCoding.encode(archive)
        let url = folder.appendingPathComponent(Self.fileName(for: archive.exportedAt))
        try coordinatedWrite(data, to: url, location: location)
        prune(location, keep: keep)
        return url
    }

    func listBackups(in location: BackupLocation) -> [BackupFile] {
        guard let folder = directory(for: location),
              let names = try? fileManager.contentsOfDirectory(atPath: folder.path) else { return [] }

        return names.compactMap { name -> BackupFile? in
            // An iCloud file not downloaded yet appears as ".<name>.icloud".
            var realName = name
            var isDownloaded = true
            if name.hasPrefix("."), name.hasSuffix(".icloud") {
                realName = String(name.dropFirst().dropLast(".icloud".count))
                isDownloaded = false
            }
            guard let date = Self.date(fromFileName: realName) else { return nil }
            let url = folder.appendingPathComponent(realName)
            let attributes = try? fileManager.attributesOfItem(atPath: folder.appendingPathComponent(name).path)
            let size = (attributes?[.size] as? NSNumber)?.int64Value ?? 0
            return BackupFile(url: url, date: date, size: size, isDownloaded: isDownloaded)
        }
        .sorted { $0.date > $1.date }
    }

    func read(_ file: BackupFile) throws -> Data {
        var coordinatorError: NSError?
        var result: Result<Data, Error> = .failure(BackupError.unreadable)
        // A coordinated read downloads an iCloud file first if needed.
        NSFileCoordinator().coordinate(readingItemAt: file.url, options: [], error: &coordinatorError) { url in
            result = Result { try Data(contentsOf: url) }
        }
        if let coordinatorError { throw coordinatorError }
        return try result.get()
    }

    func delete(_ file: BackupFile) throws {
        try fileManager.removeItem(at: file.url)
    }

    private func coordinatedWrite(_ data: Data, to url: URL, location: BackupLocation) throws {
        let options: Data.WritingOptions = location == .device ? [.atomic, .completeFileProtection] : [.atomic]
        var coordinatorError: NSError?
        var writeError: Error?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &coordinatorError) { safeURL in
            do { try data.write(to: safeURL, options: options) } catch { writeError = error }
        }
        if let error = coordinatorError ?? writeError { throw error }
    }

    private func prune(_ location: BackupLocation, keep: Int) {
        for old in listBackups(in: location).dropFirst(max(keep, 1)) {
            try? fileManager.removeItem(at: old.url)
        }
    }

    // MARK: File Names

    private static func fileNameFormatter() -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HHmmss"
        return formatter
    }

    static func fileName(for date: Date) -> String {
        filePrefix + fileNameFormatter().string(from: date) + ".json"
    }

    static func date(fromFileName name: String) -> Date? {
        guard name.hasPrefix(filePrefix), name.hasSuffix(".json") else { return nil }
        let stamp = name.dropFirst(filePrefix.count).dropLast(".json".count)
        return fileNameFormatter().date(from: String(stamp))
    }

    enum BackupError: LocalizedError {
        case locationUnavailable
        case unreadable

        var errorDescription: String? {
            switch self {
            case .locationUnavailable:
                return "iCloud Drive isn't available. Check that you're signed in to iCloud and iCloud Drive is on for Pocket Ledger."
            case .unreadable:
                return "The backup couldn't be read."
            }
        }
    }
}

// MARK: - Scheduling

@MainActor
enum AutomaticBackups {

    /// Makes a backup if one is due. Called at launch and when the app goes
    /// to the background.
    static func runIfDue(accountStore: AccountStore, transactionStore: TransactionStore) async {
        let defaults = UserDefaults.standard
        let frequency = BackupFrequency(rawValue: defaults.string(forKey: BackupSettings.frequencyKey) ?? "") ?? .off
        guard let interval = frequency.interval, accountStore.isLoaded else { return }

        let last = Date(timeIntervalSinceReferenceDate: defaults.double(forKey: BackupSettings.lastBackupKey))
        guard Date().timeIntervalSince(last) >= interval else { return }

        await backUpNow(accountStore: accountStore, transactionStore: transactionStore)
    }

    /// Backs up every book now. Returns an error message on failure.
    @discardableResult
    static func backUpNow(accountStore: AccountStore, transactionStore: TransactionStore) async -> String? {
        let defaults = UserDefaults.standard
        let location = BackupLocation(rawValue: defaults.string(forKey: BackupSettings.locationKey) ?? "") ?? .device
        let storedKeep = defaults.integer(forKey: BackupSettings.keepCountKey)
        let keep = storedKeep > 0 ? storedKeep : BackupSettings.defaultKeepCount

        do {
            let archive = try await accountStore.makeBackupArchive(transactionStore: transactionStore, allBooks: true)
            try await BackupService.shared.writeBackup(archive, to: location, keep: keep)
            defaults.set(archive.exportedAt.timeIntervalSinceReferenceDate, forKey: BackupSettings.lastBackupKey)
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
