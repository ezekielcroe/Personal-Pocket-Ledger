import Foundation

/// Represents a financial container such as a bank account, credit card, savings goal, or debt.
///
/// Accounts can be categorized into four types based on `isCredit` and `targetAmount`:
/// - **Debit** (isCredit: false, no target above 0): Cash, checking accounts
/// - **Goal** (isCredit: false, targetAmount > 0): Savings goals with target dates
/// - **Limit** (isCredit: true, targetAmount > 0): Cards with a spending limit. The
///   balance is everything spent and repaid since the account began; it doesn't reset.
/// - **Debt** (isCredit: true, targetAmount: nil or 0): Loans, installments with payoff goals
nonisolated struct Account: Identifiable, Codable, Hashable, Sendable {
    /// Unique identifier for the account.
    let id: UUID
    /// Human-readable name for the account.
    var name: String
    /// Starting balance when the account is first recorded.
    var initialAmount: Decimal
    /// Date when the account record was created.
    var created: Date
    
    /// Indicates whether this account functions as a credit account.
    /// - For debit accounts: balance increases with inflows, decreases with outflows
    /// - For credit accounts: balance increases with outflows (debt/spending), decreases with inflows (payments)
    var isCredit: Bool = false
    
    /// Optional target amount for goal tracking, spending limits, or debt payoff.
    /// - For debit accounts: represents a savings goal to reach
    /// - For limit accounts: represents a spending limit
    /// - For debt accounts: typically nil or 0 (payoff goal)
    var targetAmount: Decimal? = nil
    
    /// Optional target date for reaching a goal or paying off debt.
    /// Used to calculate required periodic contributions/payments.
    var targetDate: Date? = nil
    
    /// Frequency of contributions (Goals) or payments (Debts).
    /// Used with targetDate to calculate installment amounts.
    var paymentFrequency: PaymentFrequency? = nil
    
    /// Date when the account was archived. If nil, account is active.
    var archivedDate: Date? = nil
    
    /// The last time the user verified this balance against reality.
    var lastReconciledDate: Date? = nil
    
    /// Computed property to check if account is archived
    var isArchived: Bool {
        archivedDate != nil
    }
    
    init(id: UUID = UUID.v7(),
         name: String,
         initialAmount: Decimal = 0,
         created: Date = Date(),
         isCredit: Bool = false,
         targetAmount: Decimal? = nil,
         targetDate: Date? = nil,
         paymentFrequency: PaymentFrequency? = nil,
         archivedDate: Date? = nil,
         lastReconciledDate: Date? = nil) {
        self.id = id
        self.name = name
        self.initialAmount = initialAmount
        self.created = created
        self.isCredit = isCredit
        self.targetAmount = targetAmount
        self.targetDate = targetDate
        self.paymentFrequency = paymentFrequency
        self.archivedDate = archivedDate
        self.lastReconciledDate = lastReconciledDate
    }
    
    /// Computed property for account type classification
    /// A target above zero makes a Goal (or a Limit, for credit); without
    /// one the account is Debit (or Debt, for credit).
    var accountType: AccountType {
        Self.accountType(isCredit: isCredit, target: targetAmount)
    }
    
    /// The type an account with these settings has (also used by the New
    /// Account form before the account exists).
    static func accountType(isCredit: Bool, target: Decimal?) -> AccountType {
        guard let target, target > 0 else {
            return isCredit ? .debt : .debit
        }
        return isCredit ? .limit : .goal
    }
}

// MARK: - Supporting Enums

nonisolated enum AccountType: String, Codable, Sendable {
    case debit  = "Debit"
    case goal   = "Goal"
    case limit  = "Limit"
    case debt   = "Debt"
}

nonisolated enum PaymentFrequency: String, Codable, CaseIterable, Identifiable, Sendable {
    case weekly     = "Weekly"
    case biweekly   = "Bi-weekly"
    case monthly    = "Monthly"
    case quarterly  = "Quarterly"
    case yearly     = "Yearly"
    
    var id: String { rawValue }
    
    /// Calculates total number of periods between two dates
    func periodsBetween(from start: Date, to end: Date) -> Int {
        let calendar = Calendar.current
        let components: Calendar.Component
        let multiplier: Int
        
        switch self {
        case .weekly:
            components = .weekOfYear
            multiplier = 1
        case .biweekly:
            components = .weekOfYear
            multiplier = 2
        case .monthly:
            components = .month
            multiplier = 1
        case .quarterly:
            components = .month
            multiplier = 3
        case .yearly:
            components = .year
            multiplier = 1
        }
        
        let difference = calendar.dateComponents([components], from: start, to: end)
        let rawPeriods = difference.value(for: components) ?? 0
        return multiplier == 1 ? rawPeriods : rawPeriods / multiplier
    }
}
