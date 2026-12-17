import Foundation

nonisolated enum TransactionType: String, Codable, CaseIterable, Identifiable, Sendable {
    case inflow
    case outflow
    case transfer
    var id: String { rawValue }
}

nonisolated struct Transaction: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var linkedTransactionID: UUID?
    var type: TransactionType
    var accountID: UUID
    var categoryID: UUID
    var amount: Decimal
    var date: Date
    var isOutlier: Bool = false
    /// The Note field. Stored as "remark", its name before Who, Place and
    /// Tags existed, so older books load unchanged.
    var remark: String = ""
    /// People and vendors. Joined from the transaction's details record
    /// (see TransactionDetails.swift); never part of this type's own JSON.
    var who: [String] = []
    /// Where. One value; a comma is part of the text.
    var place: String = ""
    /// Why: deliberate labels.
    var tags: [String] = []
    /// Unknown keys of the details record, kept for newer builds.
    var detailsPreserved = PreservedFields()
    /// Unknown keys of this record, kept for newer builds.
    var preserved = PreservedFields()
    /// Tag IDs read from files written before the tag system was removed.
    /// Decoded so their names can be migrated into `remark`, never re-encoded.
    var legacyTagIDs: [UUID] = []

    init(
        id: UUID? = nil,
        linkedTransactionID: UUID? = nil,
        type: TransactionType,
        accountID: UUID,
        categoryID: UUID,
        amount: Decimal,
        date: Date = Date(),
        isOutlier: Bool = false,
        remark: String = "",
        who: [String] = [],
        place: String = "",
        tags: [String] = []
    ) {
        self.id = id ?? UUID.v7()
        self.linkedTransactionID = linkedTransactionID
        self.type = type
        self.accountID = accountID
        self.categoryID = categoryID
        self.amount = amount
        self.date = date
        self.isOutlier = isOutlier
        self.remark = remark
        self.who = who
        self.place = place
        self.tags = tags
    }

    // MARK: - Codable Compatibility
    // Custom decoding so books saved before `remark` existed still load.
    // Who, Place and Tags are deliberately absent: they travel in their own
    // record (TransactionDetails) so older builds can't strip them.
    enum CodingKeys: String, CodingKey, CaseIterable {
        case id, linkedTransactionID, type, accountID, categoryID
        case amount, date, isOutlier, remark
        case legacyTagIDs = "tagIDs"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        linkedTransactionID = try container.decodeIfPresent(UUID.self, forKey: .linkedTransactionID)
        type = try container.decode(TransactionType.self, forKey: .type)
        accountID = try container.decode(UUID.self, forKey: .accountID)
        categoryID = try container.decode(UUID.self, forKey: .categoryID)
        amount = try container.decode(Decimal.self, forKey: .amount)
        date = try container.decode(Date.self, forKey: .date)
        isOutlier = try container.decodeIfPresent(Bool.self, forKey: .isOutlier) ?? false
        remark = try container.decodeIfPresent(String.self, forKey: .remark) ?? ""
        legacyTagIDs = try container.decodeIfPresent([UUID].self, forKey: .legacyTagIDs) ?? []
        preserved = try PreservedFields(from: decoder, known: Set(CodingKeys.allCases.map(\.rawValue)))
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encodeIfPresent(linkedTransactionID, forKey: .linkedTransactionID)
        try container.encode(type, forKey: .type)
        try container.encode(accountID, forKey: .accountID)
        try container.encode(categoryID, forKey: .categoryID)
        try container.encode(amount, forKey: .amount)
        try container.encode(date, forKey: .date)
        try container.encode(isOutlier, forKey: .isOutlier)
        try container.encode(remark, forKey: .remark)
        // legacyTagIDs intentionally not encoded
        try preserved.encode(to: encoder)
    }

}
