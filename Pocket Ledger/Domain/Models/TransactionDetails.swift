//
//  TransactionDetails.swift
//  Pocket Ledger
//
//  Who, Place and Tags for one transaction, stored apart from the
//  transaction itself.
//
//  Why apart: each synced item is one CloudKit record holding its JSON. An
//  older build that edits a transaction re-encodes it without keys it
//  doesn't know, so new keys on Transaction would vanish on every device.
//  Older builds skip record types they don't recognise, so a separate
//  "TransactionDetails" record survives them untouched.
//
//  In memory the details are joined onto `Transaction` (`who`, `place`,
//  `tags`), so the rest of the app never sees the split. Files, backups and
//  sync split them out again (see `TransactionDetailsJoin`).
//

import Foundation

nonisolated struct TransactionDetails: Identifiable, Codable, Hashable, Sendable {
    /// The transaction's ID.
    let id: UUID
    var who: [String] = []
    var place: String = ""
    var tags: [String] = []
    var preserved = PreservedFields()

    init(id: UUID, who: [String] = [], place: String = "", tags: [String] = []) {
        self.id = id
        self.who = who
        self.place = place
        self.tags = tags
    }

    var isEmpty: Bool { who.isEmpty && place.isEmpty && tags.isEmpty }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id, who, place, tags
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        who = try container.decodeIfPresent([String].self, forKey: .who) ?? []
        place = try container.decodeIfPresent(String.self, forKey: .place) ?? ""
        tags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
        preserved = try PreservedFields(from: decoder, known: Set(CodingKeys.allCases.map(\.rawValue)))
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(who, forKey: .who)
        try container.encode(place, forKey: .place)
        try container.encode(tags, forKey: .tags)
        try preserved.encode(to: encoder)
    }
}

extension Transaction {
    /// This transaction's Who, Place and Tags as their own record.
    nonisolated var details: TransactionDetails {
        get {
            var details = TransactionDetails(id: id, who: who, place: place, tags: tags)
            details.preserved = detailsPreserved
            return details
        }
        set {
            who = newValue.who
            place = newValue.place
            tags = newValue.tags
            detailsPreserved = newValue.preserved
        }
    }
}

/// Joins details onto transactions after reading, and splits them out
/// before writing.
nonisolated enum TransactionDetailsJoin {

    /// Puts each details record on its transaction. Returns the records with
    /// no transaction (orphans), which are kept so a sync that delivers a
    /// details record before its transaction doesn't lose it.
    static func join(_ details: [TransactionDetails],
                     into transactions: inout [Transaction]) -> [TransactionDetails] {
        guard !details.isEmpty else { return [] }
        var byID = Dictionary(details.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        for index in transactions.indices {
            if let match = byID.removeValue(forKey: transactions[index].id) {
                transactions[index].details = match
            }
        }
        return byID.values.sorted { $0.id.uuidString < $1.id.uuidString }
    }

    /// The details records to write: one per transaction that has any,
    /// plus the orphans, in a stable order.
    static func split(_ transactions: [Transaction],
                      orphans: [TransactionDetails]) -> [TransactionDetails] {
        var result: [TransactionDetails] = transactions.map(\.details)
            .filter { !$0.isEmpty || !$0.preserved.isEmpty }
        let ids = Set(result.map(\.id))
        result.append(contentsOf: orphans.filter { !ids.contains($0.id) })
        return result.sorted { $0.id.uuidString < $1.id.uuidString }
    }
}
