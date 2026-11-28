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
                            .font(.title2)
                            .foregroundStyle(Color.confirmed)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading) {
                            Text("Goal Reached")
                                .font(.headline)
                            Text("Unlock these funds to spend them.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    
                    Button {
                        accountStore.convertGoalToDebit(liveAccount.id)
                    } label: {
                        Text("Unlock as a Debit Account")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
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
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.title2)
                            .foregroundStyle(Color.problem)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading) {
                            Text("Over the Limit")
                                .font(.headline)
                            Text("Stop spending on this account?")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    
                    Text("As a Debt account it takes no more spending, only payments, until the balance is paid down.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    
                    Button {
                        accountStore.convertLimitToDebt(liveAccount.id)
                    } label: {
                        Text("Convert to a Debt Account")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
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
                        Text("Turn Back into a Limit Account")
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
                    
                    Text("Set a target amount and this becomes a Goal account, locked until you reach it.")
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
                    .padding(.top, 4)
                }
                .padding(.vertical, 4)
            }
        }
    }
    
    // MARK: - Reconciliation Traffic Light
        
    @ViewBuilder
    var reconciliationStatusSection: some View {
        Section(header: Text("Checked Against Your Bank")) {
            HStack(spacing: 12) {
                Image(systemName: liveAccount.reconciliationFreshness().symbol)
                    .font(.title3)
                    .foregroundStyle(reconciliationColor)
                    .accessibilityHidden(true)
                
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
        guard let days = daysSinceReconciliation else { return "Not checked yet" }

        if days == 0 { return "Checked today" }
        if days == 1 { return "Checked yesterday" }
        return "Checked \(days) days ago"
    }
    
    var reconciliationSubtitle: String {
        guard let days = daysSinceReconciliation else {
            return "Compare this balance with your bank to trust it."
        }

        if days < 7 { return "This balance matches your bank." }
        if days < 30 { return "Worth a quick check against your bank." }
        return "This balance may have drifted from your bank."
    }
    
}
