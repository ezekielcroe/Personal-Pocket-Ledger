//
//  AccountDetailView+Status.swift
//  Pocket Ledger
//
//  Account detail: conversions between account types, and how
//  recently the balance was reconciled.
//

import SwiftUI

extension AccountDetailView {

    // MARK: - State Machine Actions (Goal/Limit Conversion)

    @ViewBuilder
    var accountActionSection: some View {
        let balance = accountStore.balance(for: liveAccount, transactions: transactionStore.transactions)
        
        // SCENARIO 1: Goal -> Debit (The "Unlock" Ceremony)
        if liveAccount.accountType == .goal,
           let target = liveAccount.targetAmount,
           balance >= target {
            
            Section {
                VStack(spacing: 12) {
                    HStack {
                        Image(systemName: "lock.open.fill")
                            .font(.title)
                            .foregroundColor(.green)
                        VStack(alignment: .leading) {
                            Text("Goal Reached!")
                                .font(.headline)
                            Text("Unlock these funds to spend them.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    
                    Button {
                        accountStore.convertGoalToDebit(liveAccount.id)
                    } label: {
                        Text("Convert to Spending Account")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.green)
                            .foregroundColor(.white)
                            .cornerRadius(10)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        
        // SCENARIO 2: Limit -> Debt (The "Circuit Breaker")
        else if liveAccount.accountType == .limit,
                let limit = liveAccount.targetAmount,
                balance > limit {
            
            Section {
                VStack(spacing: 12) {
                    HStack {
                        Image(systemName: "snowflake")
                            .font(.title)
                            .foregroundColor(.blue) // Cold/Frozen metaphor
                        VStack(alignment: .leading) {
                            Text("Limit Exceeded")
                                .font(.headline)
                            Text("Freeze spending on this account?")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    
                    Text("Converting to Debt prevents further outflows until the balance is paid down.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    
                    Button {
                        accountStore.convertLimitToDebt(liveAccount.id)
                    } label: {
                        Text("Freeze Account & Convert to Debt")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.red) // Warning color
                            .foregroundColor(.white)
                            .cornerRadius(10)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        
        // SCENARIO 3: Debt -> Limit (Recovery)
        else if liveAccount.accountType == .debt,
                balance <= 0, // Paid off
                liveAccount.isCredit { // Ensure it's a credit account, not a loan
            
            Section {
                Button {
                   showingEditSheet = true
                } label: {
                    HStack {
                        Image(systemName: "arrow.counterclockwise")
                        Text("Reactivate Limit")
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                }
            }
        }
        
        // SCENARIO 4: Debit -> Goal (Lock to save)
        else if liveAccount.accountType == .debit {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Saving up for something?")
                        .font(.headline)
                    
                    Text("Lock this account by setting a target amount to convert it into a Goal account.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    Button {
                        // Action: Open the Edit Sheet so they can add the Target Amount
                        showingEditSheet = true
                    } label: {
                        Label("Convert to Goal", systemImage: "lock.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.blue) // Matches the Goal color theme
                    .padding(.top, 4)
                }
                .padding(.vertical, 4)
            }
        }
    }
    
    // MARK: - Reconciliation Traffic Light
        
    @ViewBuilder
    var reconciliationStatusSection: some View {
        Section(header: Text("Verification Status")) {
            HStack(spacing: 12) {
                // 1. The Light
                Circle()
                    .fill(reconciliationColor)
                    .frame(width: 12, height: 12)
                    .shadow(color: reconciliationColor.opacity(0.5), radius: 4, x: 0, y: 0)
                
                // 2. The Text
                VStack(alignment: .leading, spacing: 4) {
                    Text(reconciliationTitle)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundColor(.primary)
                    
                    Text(reconciliationSubtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                Spacer()
            }
            .padding(.vertical, 4)
        }
    }
    
    // MARK: - Reconciliation Logic
    
    var daysSinceReconciliation: Int? {
        liveAccount.daysSinceReconciled()
    }
    
    var reconciliationColor: Color {
        liveAccount.reconciliationFreshness().color
    }
    
    var reconciliationTitle: String {
        guard let days = daysSinceReconciliation else { return "Never Reconciled" }
        
        if days == 0 { return "Verified Today" }
        if days == 1 { return "Verified Yesterday" }
        return "Verified \(days) days ago"
    }
    
    var reconciliationSubtitle: String {
        guard let days = daysSinceReconciliation else {
            return "Balance accuracy is unverified."
        }
        
        if days < 7 { return "Balance is fresh and trusted." }
        if days < 30 { return "It might be time for a quick check." }
        return "Balance may not match reality."
    }
    
}
