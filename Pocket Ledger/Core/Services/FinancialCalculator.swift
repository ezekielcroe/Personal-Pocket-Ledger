//
//  FinancialCalculator.swift
//  Pocket Ledger
//
//  Created by Zhi Zheng Yeo on 10/2/26.
//

import Foundation

/// An account's lifetime totals and its average month.
struct AccountStats {
    var totalInflow: Decimal
    var totalOutflow: Decimal
    /// Totals spread over the months between the first and last
    /// transaction (at least one month).
    var monthlyInflow: Decimal
    var monthlyOutflow: Decimal
}

/// Pure logic struct. No state. Just inputs and outputs.
struct FinancialCalculator {

    // MARK: - Account Balance
    
    /// Calculates the current balance for a single account based on the provided transaction history.
    static func balance(for account: Account, in transactions: [Transaction]) -> Decimal {
        let inflow = transactions
            .filter { $0.accountID == account.id && $0.type == .inflow }
            .reduce(Decimal.zero) { $0 + $1.amount }

        let outflow = transactions
            .filter { $0.accountID == account.id && $0.type == .outflow }
            .reduce(Decimal.zero) { $0 + $1.amount }

        if account.isCredit {
            return account.initialAmount + outflow - inflow
        } else {
            return account.initialAmount + inflow - outflow
        }
    }

    // MARK: - Debt Payments

    /// The most that can be paid into `account` without taking a Debt
    /// account below zero, which is what's still owed. Transactions in
    /// `excludedIDs` are left out first, so editing a payment gives its own
    /// amount back. Nil for other account types, which have no cap.
    static func maxPayment(into account: Account, in transactions: [Transaction],
                           excluding excludedIDs: Set<UUID> = []) -> Decimal? {
        guard account.accountType == .debt else { return nil }
        let others = transactions.filter { !excludedIDs.contains($0.id) }
        return max(balance(for: account, in: others), 0)
    }

    // MARK: - Account Statistics
    
    /// Lifetime totals and monthly averages for an account.
    static func stats(for account: Account, in transactions: [Transaction]) -> AccountStats {
        let accountTransactions = transactions.filter { $0.accountID == account.id }

        let totalInflow = accountTransactions.filter { $0.type == .inflow }.reduce(Decimal.zero) { $0 + $1.amount }
        let totalOutflow = accountTransactions.filter { $0.type == .outflow }.reduce(Decimal.zero) { $0 + $1.amount }

        let dates = accountTransactions.map { $0.date }
        let start = dates.min() ?? account.created
        let end = dates.max() ?? account.created
        let days = (Calendar.current.dateComponents([.day], from: start, to: end).day ?? 0) + 1
        let months = max(Decimal(days) / 30, 1)

        return AccountStats(totalInflow: totalInflow,
                            totalOutflow: totalOutflow,
                            monthlyInflow: totalInflow / months,
                            monthlyOutflow: totalOutflow / months)
    }
    
    /// Money in and out across `transactions` within `interval`.
    static func flows(of transactions: [Transaction], in interval: DateInterval) -> (inflow: Decimal, outflow: Decimal) {
        var inflow = Decimal.zero, outflow = Decimal.zero
        for tx in transactions where tx.date >= interval.start && tx.date < interval.end {
            switch tx.type {
            case .inflow:   inflow += tx.amount
            case .outflow:  outflow += tx.amount
            case .transfer: break
            }
        }
        return (inflow, outflow)
    }
    
    // MARK: - Group Balance
    
    /// Calculates balance for a group by summing unique member accounts.
    /// Requires access to all groups (for recursion) and all accounts (for lookups).
    static func groupBalance(_ group: AccountGroup,
                             in accountGroups: [AccountGroup],
                             accounts: [Account],
                             transactions: [Transaction]) -> Decimal {
        
        // 1. Get all unique account IDs in this group hierarchy
        let uniqueAccountIDs = group.allAccountIDs(in: accountGroups, accounts: accounts)
        
        var total: Decimal = 0
        
        // 2. Sum them up (applying Debit vs Credit logic)
        for accountID in uniqueAccountIDs {
            if let account = accounts.first(where: { $0.id == accountID }) {
                let accountBalance = balance(for: account, in: transactions)
                
                // Credit accounts (debts) subtract from total wealth
                if account.isCredit {
                    total -= accountBalance
                } else {
                    total += accountBalance
                }
            }
        }
        
        return total
    }
}
