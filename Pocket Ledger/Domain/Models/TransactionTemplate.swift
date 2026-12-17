import Foundation

nonisolated struct TransactionTemplate: Identifiable, Codable, Hashable, Equatable, Sendable {
    var id = UUID()
    var name: String
    var type: TransactionType
    var accountID: UUID?
    var categoryID: UUID?
    var isOutlier: Bool
    var transferTargetAccountID: UUID?
    /// Pre-filled Note for the transaction form (stored as "remark").
    var remark: String = ""
    /// Pre-filled Who, Place and Tags. Written only when set, so templates
    /// saved before these existed keep the same bytes (and aren't all
    /// re-uploaded by iCloud sync).
    var who: [String] = []
    var place: String = ""
    var tags: [String] = []
    /// Unknown keys, kept for newer builds.
    var preserved = PreservedFields()
    /// Tag IDs read from templates saved before the tag system was removed.
    /// Decoded so their names can be migrated into `remark`, never re-encoded.
    var legacyTagIDs: [UUID] = []
    
    // New: Reminder Schedule
    var reminderSchedule: ReminderSchedule?
    
    // MARK: - Codable Compatibility
    // Custom decoding so templates saved before `remark` existed still load.
    enum CodingKeys: String, CodingKey, CaseIterable {
        case id, name, type, accountID, categoryID
        case isOutlier, transferTargetAccountID, remark, reminderSchedule
        case who, place, tags
        case legacyTagIDs = "tagIDs"
    }
    
    init(id: UUID = UUID(),
         name: String,
         type: TransactionType,
         accountID: UUID? = nil,
         categoryID: UUID? = nil,
         isOutlier: Bool = false,
         transferTargetAccountID: UUID? = nil,
         remark: String = "",
         who: [String] = [],
         place: String = "",
         tags: [String] = [],
         reminderSchedule: ReminderSchedule? = nil) {
        self.id = id
        self.name = name
        self.type = type
        self.accountID = accountID
        self.categoryID = categoryID
        self.isOutlier = isOutlier
        self.transferTargetAccountID = transferTargetAccountID
        self.remark = remark
        self.who = who
        self.place = place
        self.tags = tags
        self.reminderSchedule = reminderSchedule
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        type = try container.decode(TransactionType.self, forKey: .type)
        accountID = try container.decodeIfPresent(UUID.self, forKey: .accountID)
        categoryID = try container.decodeIfPresent(UUID.self, forKey: .categoryID)
        isOutlier = try container.decodeIfPresent(Bool.self, forKey: .isOutlier) ?? false
        transferTargetAccountID = try container.decodeIfPresent(UUID.self, forKey: .transferTargetAccountID)
        remark = try container.decodeIfPresent(String.self, forKey: .remark) ?? ""
        reminderSchedule = try container.decodeIfPresent(ReminderSchedule.self, forKey: .reminderSchedule)
        legacyTagIDs = try container.decodeIfPresent([UUID].self, forKey: .legacyTagIDs) ?? []
        who = try container.decodeIfPresent([String].self, forKey: .who) ?? []
        place = try container.decodeIfPresent(String.self, forKey: .place) ?? ""
        tags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
        preserved = try PreservedFields(from: decoder, known: Set(CodingKeys.allCases.map(\.rawValue)))
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(type, forKey: .type)
        try container.encodeIfPresent(accountID, forKey: .accountID)
        try container.encodeIfPresent(categoryID, forKey: .categoryID)
        try container.encode(isOutlier, forKey: .isOutlier)
        try container.encodeIfPresent(transferTargetAccountID, forKey: .transferTargetAccountID)
        try container.encode(remark, forKey: .remark)
        try container.encodeIfPresent(reminderSchedule, forKey: .reminderSchedule)
        if !who.isEmpty { try container.encode(who, forKey: .who) }
        if !place.isEmpty { try container.encode(place, forKey: .place) }
        if !tags.isEmpty { try container.encode(tags, forKey: .tags) }
        // legacyTagIDs intentionally not encoded
        try preserved.encode(to: encoder)
    }
}

nonisolated struct ReminderSchedule: Codable, Hashable, Equatable, Sendable {
    enum Frequency: String, CaseIterable, Codable, Identifiable, Sendable {
        case daily = "Daily"
        case weekly = "Weekly"
        case monthly = "Monthly"
        var id: String { rawValue }
    }
    
    var frequency: Frequency
    var hour: Int
    var minute: Int
    var dayOfWeek: Int?
    var dayOfMonth: Int?
}

nonisolated extension ReminderSchedule {
    /// "Daily at 9:00 AM", "Mondays at 8:30 AM", "Monthly on day 31 at 9:00 AM".
    var summary: String {
        let time = Calendar.current.date(from: DateComponents(hour: hour, minute: minute))?
            .formatted(date: .omitted, time: .shortened) ?? ""
        switch frequency {
        case .daily:
            return "Daily at \(time)"
        case .weekly:
            let names = Calendar.current.weekdaySymbols
            guard let day = dayOfWeek, (1...7).contains(day) else { return "Weekly at \(time)" }
            return "\(names[day - 1])s at \(time)"
        case .monthly:
            return "Monthly on day \(dayOfMonth ?? 1) at \(time)"
        }
    }
}
