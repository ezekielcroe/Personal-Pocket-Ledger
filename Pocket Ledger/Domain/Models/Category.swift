import Foundation

nonisolated enum CategoryType: String, Codable, CaseIterable, Identifiable, Sendable {
    case inflow
    case outflow
    var id: String { rawValue }
}

/// Categories the app creates for its own bookkeeping. Identified by this
/// role rather than by name, so renaming one (or creating your own
/// "Transfer" category) can't change how money is counted.
nonisolated enum CategorySystemRole: String, Codable, Sendable {
    /// Both legs of a transfer between your own accounts.
    case transfer
    /// "The Plug" — a reconciliation adjustment.
    case reconciliationAdjustment
}

nonisolated struct Category: Identifiable, Codable, Hashable, Sendable {
    /// The categories every new book starts with. Edit this list to change
    /// what new (and erased) books get; existing books are unaffected.
    static var starterSet: [Category] {
        [Category(name: "Food",      type: .outflow, emoji: "🍱"),
         Category(name: "Housing",   type: .outflow, emoji: "🏠"),
         Category(name: "Lifestyle", type: .outflow, emoji: "🎨"),
         Category(name: "Income",    type: .inflow,  emoji: "💰")]
    }

    let id: UUID
    var name: String
    var type: CategoryType
    var emoji: String
    /// Archived categories are hidden from selection lists but preserved in history.
    var isArchived: Bool = false
    /// Set only on categories the app manages. nil for user categories.
    var systemRole: CategorySystemRole? = nil

    init(id: UUID = UUID(), name: String, type: CategoryType, emoji: String = "",
         isArchived: Bool = false, systemRole: CategorySystemRole? = nil) {
        self.id = id
        self.name = name
        self.type = type
        self.emoji = emoji
        self.isArchived = isArchived
        self.systemRole = systemRole
    }
    
    // MARK: - Codable Compatibility
    enum CodingKeys: String, CodingKey {
        case id, name, type, emoji, isArchived, systemRole
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        type = try container.decode(CategoryType.self, forKey: .type)
        emoji = try container.decode(String.self, forKey: .emoji)
        isArchived = try container.decodeIfPresent(Bool.self, forKey: .isArchived) ?? false
        // Absent in files written before roles existed; assigned on load
        // by TransactionStore.assignSystemRoles().
        systemRole = try container.decodeIfPresent(CategorySystemRole.self, forKey: .systemRole)
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(type, forKey: .type)
        try container.encode(emoji, forKey: .emoji)
        try container.encode(isArchived, forKey: .isArchived)
        try container.encodeIfPresent(systemRole, forKey: .systemRole)
    }
}

nonisolated extension Category {
    /// Default name of the category the transfer flow creates for both legs.
    static let transferName = "Transfer"
    /// Default name of the category the Reconcile tool creates for "The Plug".
    static let reconciliationAdjustmentName = "Reconciliation Adjustment"

    /// Categories the app creates for its own bookkeeping. They're never
    /// offered as choices, and can't be edited or deleted.
    var isSystemCategory: Bool { systemRole != nil }
}
