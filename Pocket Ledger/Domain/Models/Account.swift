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

// MARK: - Plans and Reconciliation

/// Regular payments that reach a target by a date.
nonisolated struct InstallmentPlan: Equatable, Sendable {
    let periods: Int
    let amountPerPeriod: Decimal
}

/// How recently an account's balance was checked against the bank.
nonisolated enum ReconciliationFreshness: Int, Comparable, Sendable {
    case fresh = 0      // under 7 days
    case stale = 1      // 7–29 days
    case overdue = 2    // 30+ days, or never

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// A state worth calling out on an account, shown with a symbol and words.
enum AccountMilestone: Equatable {
    /// A Goal reached its target.
    case goalReached
    /// A Debt is down to zero.
    case paidOff
    /// A Limit went past its limit by this much.
    case overLimit(by: Decimal)
    /// A Debit account went below zero.
    case overdrawn

    /// Good news (reached, paid off) as opposed to a problem.
    var isGood: Bool {
        switch self {
        case .goalReached, .paidOff: return true
        case .overLimit, .overdrawn: return false
        }
    }
}

extension Account {
    /// How far along the account is toward what it's for, from 0 to 1.
    /// Goals fill toward their target, Limits toward their limit, and Debts
    /// as they're paid down from their starting balance. Nil for Debit
    /// accounts, and for anything without a figure to measure against.
    func progress(balance: Decimal) -> Double? {
        func clamped(_ value: Decimal) -> Double {
            min(max(NSDecimalNumber(decimal: value).doubleValue, 0), 1)
        }
        switch accountType {
        case .goal, .limit:
            guard let target = targetAmount, target > 0 else { return nil }
            return clamped(balance / target)
        case .debt:
            guard initialAmount > 0 else { return balance <= 0 ? 1 : nil }
            return clamped(1 - balance / initialAmount)
        case .debit:
            return nil
        }
    }

    /// The milestone this balance has reached, if any.
    func milestone(balance: Decimal) -> AccountMilestone? {
        switch accountType {
        case .debit:
            return balance < 0 ? .overdrawn : nil
        case .goal:
            guard let target = targetAmount, target > 0, balance >= target else { return nil }
            return .goalReached
        case .limit:
            guard let target = targetAmount, balance > target else { return nil }
            return .overLimit(by: balance - target)
        case .debt:
            return balance <= 0 ? .paidOff : nil
        }
    }
}

extension Account {
    /// What's left to save (Goal) or pay off (Debt) from `balance`. Nil for
    /// Debit and Limit accounts, which have nothing to reach.
    static func amountToGo(type: AccountType, balance: Decimal, target: Decimal?) -> Decimal? {
        switch type {
        case .goal:  return target.map { max($0 - balance, 0) }
        case .debt:  return max(balance, 0)
        case .debit, .limit: return nil
        }
    }

    /// The payment per period that reaches the goal or pays off the debt by
    /// `targetDate`. Nil when there's nothing to reach or less than one
    /// period left.
    static func installmentPlan(type: AccountType, balance: Decimal, target: Decimal?,
                                frequency: PaymentFrequency, targetDate: Date,
                                now: Date = Date()) -> InstallmentPlan? {
        guard targetDate > now,
              let remaining = amountToGo(type: type, balance: balance, target: target) else { return nil }
        let periods = frequency.periodsBetween(from: now, to: targetDate)
        guard periods > 0 else { return nil }
        return InstallmentPlan(periods: periods, amountPerPeriod: remaining / Decimal(periods))
    }

    /// Whole days since the balance was last reconciled, or nil if never.
    func daysSinceReconciled(now: Date = Date(), calendar: Calendar = .current) -> Int? {
        guard let date = lastReconciledDate else { return nil }
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: date),
                                       to: calendar.startOfDay(for: now)).day
    }

    func reconciliationFreshness(now: Date = Date()) -> ReconciliationFreshness {
        guard let days = daysSinceReconciled(now: now) else { return .overdue }
        if days < 7 { return .fresh }
        if days < 30 { return .stale }
        return .overdue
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
