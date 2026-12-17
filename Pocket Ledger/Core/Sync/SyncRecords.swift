//
//  SyncRecords.swift
//  Pocket Ledger
//
//  How a book maps onto CloudKit records. Each book is a record zone; each
//  account, transaction, category and so on is one record whose content is
//  the item's JSON, stored in an end-to-end encrypted field.
//
//  Nothing here talks to CloudKit, so it can be unit tested.
//

import Foundation
import CryptoKit

nonisolated enum SyncRecordType: String, CaseIterable, Sendable {
    case book = "Book"
    case account = "Account"
    case accountGroup = "AccountGroup"
    case transaction = "Transaction"
    /// Who, Place and Tags of one transaction, keyed by its ID. A record of
    /// its own so older builds, which skip types they don't know, never
    /// strip it (see TransactionDetails.swift).
    case transactionDetails = "TransactionDetails"
    case category = "Category"
    case template = "Template"
    case insightPreset = "InsightPreset"
    case remarkBucket = "RemarkBucket"
}

/// The synced part of a book's own metadata. `lastOpened` is per device and
/// deliberately left out, or every launch would upload a change.
nonisolated struct SyncedBookInfo: Codable, Equatable, Sendable {
    var name: String
    var created: Date
}

/// One record's worth of content, ready to upload or compare.
nonisolated struct SyncPayload: Equatable, Sendable {
    let type: SyncRecordType
    let id: UUID?          // nil for the book's own record
    let data: Data

    var hash: String { SyncCoding.hash(data) }
}

/// A change to apply to a local book, received from CloudKit.
nonisolated enum RemoteChange: Sendable, Equatable {
    case upsert(SyncRecordType, Data)
    case delete(SyncRecordType, UUID)
}

nonisolated enum SyncCoding {
    /// Key order is fixed so the same content always gives the same bytes
    /// (and so the same hash).
    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    static func hash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static let bookRecordName = "Book"

    /// Record names are "<Type>.<UUID>", so the type can be read back from
    /// a deletion, which carries only the record ID.
    static func recordName(_ type: SyncRecordType, _ id: UUID?) -> String {
        guard let id else { return bookRecordName }
        return "\(type.rawValue).\(id.uuidString)"
    }

    static func parse(recordName: String) -> (SyncRecordType, UUID?)? {
        if recordName == bookRecordName { return (.book, nil) }
        let parts = recordName.split(separator: ".", maxSplits: 1)
        guard parts.count == 2,
              let type = SyncRecordType(rawValue: String(parts[0])),
              let id = UUID(uuidString: String(parts[1])) else { return nil }
        return (type, id)
    }
}

extension BookSnapshot {

    /// Every record in this book, keyed by record name.
    nonisolated func payloads() throws -> [String: SyncPayload] {
        let encoder = SyncCoding.encoder()
        var result: [String: SyncPayload] = [:]

        func add<T: Encodable & Identifiable>(_ items: [T], as type: SyncRecordType) throws where T.ID == UUID {
            for item in items {
                let payload = SyncPayload(type: type, id: item.id, data: try encoder.encode(item))
                result[SyncCoding.recordName(type, item.id)] = payload
            }
        }

        let info = SyncedBookInfo(name: book.name, created: book.created)
        result[SyncCoding.bookRecordName] = SyncPayload(type: .book, id: nil, data: try encoder.encode(info))
        try add(accounts, as: .account)
        try add(accountGroups, as: .accountGroup)
        try add(transactions, as: .transaction)
        try add(TransactionDetailsJoin.split(transactions, orphans: orphanDetails), as: .transactionDetails)
        try add(categories, as: .category)
        try add(templates, as: .template)
        try add(insightPresets, as: .insightPreset)
        try add(remarkBuckets, as: .remarkBucket)
        return result
    }

    /// Applies changes from CloudKit. Items that fail to decode (for example
    /// from a newer app version with an incompatible format) are skipped
    /// rather than failing the whole batch.
    nonisolated mutating func apply(_ changes: [RemoteChange]) {
        let decoder = SyncCoding.decoder()

        func upsert<T: Decodable & Identifiable>(_ data: Data, into items: inout [T]) where T.ID == UUID {
            guard let item = try? decoder.decode(T.self, from: data) else { return }
            if let index = items.firstIndex(where: { $0.id == item.id }) {
                items[index] = item
            } else {
                items.append(item)
            }
        }

        for change in changes {
            switch change {
            case .upsert(.book, let data):
                if let info = try? decoder.decode(SyncedBookInfo.self, from: data) {
                    book.name = info.name
                    book.created = info.created
                }
            case .upsert(.account, let data):       upsert(data, into: &accounts)
            case .upsert(.accountGroup, let data):  upsert(data, into: &accountGroups)
            case .upsert(.transaction, let data):
                // The transaction record never carries details, so keep the
                // ones already here (or waiting as an orphan).
                guard var item = try? decoder.decode(Transaction.self, from: data) else { break }
                if let index = transactions.firstIndex(where: { $0.id == item.id }) {
                    item.details = transactions[index].details
                    transactions[index] = item
                } else {
                    if let orphan = orphanDetails.firstIndex(where: { $0.id == item.id }) {
                        item.details = orphanDetails.remove(at: orphan)
                    }
                    transactions.append(item)
                }
            case .upsert(.transactionDetails, let data):
                guard let details = try? decoder.decode(TransactionDetails.self, from: data) else { break }
                if let index = transactions.firstIndex(where: { $0.id == details.id }) {
                    transactions[index].details = details
                } else {
                    upsert(data, into: &orphanDetails)
                }
            case .upsert(.category, let data):      upsert(data, into: &categories)
            case .upsert(.template, let data):      upsert(data, into: &templates)
            case .upsert(.insightPreset, let data): upsert(data, into: &insightPresets)
            case .upsert(.remarkBucket, let data):  upsert(data, into: &remarkBuckets)

            case .delete(.book, _):
                break // A book goes away by deleting its zone, not its record.
            case .delete(.account, let id):       accounts.removeAll { $0.id == id }
            case .delete(.accountGroup, let id):  accountGroups.removeAll { $0.id == id }
            case .delete(.transaction, let id):
                // Its details go too; the next diff deletes their record.
                transactions.removeAll { $0.id == id }
                orphanDetails.removeAll { $0.id == id }
            case .delete(.transactionDetails, let id):
                if let index = transactions.firstIndex(where: { $0.id == id }) {
                    transactions[index].details = TransactionDetails(id: id)
                }
                orphanDetails.removeAll { $0.id == id }
            case .delete(.category, let id):      categories.removeAll { $0.id == id }
            case .delete(.template, let id):      templates.removeAll { $0.id == id }
            case .delete(.insightPreset, let id): insightPresets.removeAll { $0.id == id }
            case .delete(.remarkBucket, let id):  remarkBuckets.removeAll { $0.id == id }
            }
        }
    }
}

// MARK: - Change Tracking

/// What this device knows about one record on the server.
nonisolated struct RecordSyncMeta: Codable, Equatable, Sendable {
    /// CloudKit's system fields (including the change tag) from the last
    /// time this device saw the record, so the next save isn't a conflict.
    var systemFields: Data?
    /// Hash of the content the server is known to hold.
    var confirmedHash: String?
    /// Hash of local content waiting to be uploaded, if any.
    var pendingHash: String?
    /// When the pending local change was first noticed. Compared with the
    /// server copy's time when both sides changed (newest wins).
    var localModifiedAt: Date?
}

/// The outcome of comparing a book on disk with what the server holds.
nonisolated struct SyncDiff: Equatable, Sendable {
    var recordsToSave: [String] = []
    var recordsToDelete: [String] = []
    /// Records whose local copy went back to the server's version, so a
    /// queued upload can be dropped.
    var savesToCancel: [String] = []
    var metas: [String: RecordSyncMeta] = [:]

    var isEmpty: Bool { recordsToSave.isEmpty && recordsToDelete.isEmpty && savesToCancel.isEmpty }

    /// Compares local payloads with known server state.
    /// - A record whose content differs from the server's is queued to save.
    /// - A record the server has but the book no longer does is queued to delete.
    static func compute(payloads: [String: SyncPayload],
                        metas: [String: RecordSyncMeta],
                        now: Date = Date()) -> SyncDiff {
        var diff = SyncDiff(metas: metas)

        for (name, payload) in payloads {
            let hash = payload.hash
            var meta = metas[name] ?? RecordSyncMeta()

            if meta.confirmedHash == hash {
                if meta.pendingHash != nil {
                    meta.pendingHash = nil
                    meta.localModifiedAt = nil
                    diff.savesToCancel.append(name)
                }
            } else {
                if meta.pendingHash != hash {
                    meta.pendingHash = hash
                    meta.localModifiedAt = now
                }
                // Re-queued even if already pending: adding is idempotent,
                // and it heals a queue lost to a crash.
                diff.recordsToSave.append(name)
            }
            diff.metas[name] = meta
        }

        for name in metas.keys where payloads[name] == nil {
            diff.recordsToDelete.append(name)
        }

        diff.recordsToSave.sort()
        diff.recordsToDelete.sort()
        diff.savesToCancel.sort()
        return diff
    }
}
