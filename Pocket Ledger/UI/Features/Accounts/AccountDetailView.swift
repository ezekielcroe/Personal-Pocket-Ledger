import SwiftUI
import UIKit

/// Displays details about an account including its transactions and statistics.
struct AccountDetailView: View {
    @EnvironmentObject var accountStore: AccountStore
    @EnvironmentObject var transactionStore: TransactionStore
    @Environment(\.dismiss) var dismiss
    
    let account: Account

    @AppStorage("currencySymbol") var currencySymbol: String = "$"
    @AppStorage("fiscalStartDay") var fiscalStartDay: Int = 1
    
    @State var showingEditSheet = false
    @State var showingDeleteConfirmation = false
    
    var liveAccount: Account {
        accountStore.accounts.first(where: { $0.id == account.id }) ?? account
    }
    
    var body: some View {
        List {
            // SECTION: Archived Banner
            if liveAccount.isArchived {
                Section {
                    HStack {
                        Image(systemName: "archivebox.fill")
                            .foregroundStyle(.secondary)
                        VStack(alignment: .leading) {
                            Text("Archived")
                                .font(.headline)
                            Text("This account is hidden from the main list.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            
            // SECTION 1: Balance
            balanceSection
            
            // SECTION 2: Actions (Unlock/Freeze)
            // Added this here so it appears prominently under the balance
            accountActionSection
            
            // SECTION 3: Verification
            reconciliationStatusSection
            
            // SECTION 4: Target Progress
            if shouldShowTargetProgress {
                targetProgressSection
            }
            
            // SECTION 5: Installment Calculator
            if shouldShowInstallmentCalculator {
                installmentCalculatorSection
            }
            
            // SECTION 6: Statistics
            statisticsSection
            
            // SECTION 7: Recent Transactions
            recentTransactionsSection
            
            // SECTION 8: Archive/Delete Actions
            archiveSection
        }
        
        .onChange(of: liveAccount.accountType) { _, newType in
            // A warning when it becomes a Debt account, otherwise success.
            Haptics.notify(newType == .debt ? .warning : .success)
        }
        
        .navigationTitle(liveAccount.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button {
                        showingEditSheet = true
                    } label: {
                        Label("Edit Account", systemImage: "pencil")
                    }
                    
                    if liveAccount.isArchived {
                        Button {
                            withMotion { accountStore.unarchiveAccount(liveAccount) }
                        } label: {
                            Label("Unarchive", systemImage: "arrow.uturn.backward")
                        }
                    } else {
                        Button {
                            withMotion { accountStore.archiveAccount(liveAccount) }
                        } label: {
                            Label("Archive", systemImage: "archivebox")
                        }
                    }
                    
                    Divider()
                    
                    Button(role: .destructive) {
                        showingDeleteConfirmation = true
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                } label: {
                    Label("Account Actions", systemImage: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showingEditSheet) {
            EditAccountView(account: liveAccount)
        }
        .alert("Delete “\(liveAccount.name)”?", isPresented: $showingDeleteConfirmation) {
            Button("Cancel", role: .cancel) { }
            Button("Delete Account", role: .destructive) {
                accountStore.deleteAccount(liveAccount)
                dismiss() // Pop back to list
            }
        } message: {
            Text("Its transactions stay in your history but will show the account as Unknown. This can't be undone.")
        }
    }
    
    // MARK: - Computed Properties
    
    var shouldShowTargetProgress: Bool {
        if liveAccount.accountType == .debt {
            return true
        }
        return liveAccount.targetAmount != nil && liveAccount.targetAmount! > 0
    }
    
    var shouldShowInstallmentCalculator: Bool {
        guard liveAccount.targetDate != nil && liveAccount.paymentFrequency != nil else {
            return false
        }
        return liveAccount.accountType == .goal || liveAccount.accountType == .debt
    }
    
    var balanceLabel: String {
        switch liveAccount.accountType {
        case .debit:  return "Balance"
        case .goal:   return "Saved So Far"
        case .limit:  return "Limit Used"
        case .debt:   return "Still Owed"
        }
    }
    
    var balanceSubtitle: String? {
        switch liveAccount.accountType {
        case .debit:
            let change = accountStore.balance(for: liveAccount, transactions: transactionStore.transactions) - liveAccount.initialAmount
            let prefix = change >= 0 ? "+" : ""
            return "Change from start: \(prefix)\(change.formattedCurrency(symbol: currencySymbol))"
            
        default:
            return nil
        }
    }
    
    var progressSectionTitle: String {
        switch liveAccount.accountType {
        case .goal:   return "Goal Progress"
        case .limit:  return "Limit Used"
        case .debt:   return "Payoff Progress"
        default:      return "Progress"
        }
    }
    
    var currentAmountLabel: String {
        switch liveAccount.accountType {
        case .goal:   return "Saved"
        case .limit:  return "Used"
        case .debt:   return "Owed"
        default:      return "Current"
        }
    }
    
    var targetAmountLabel: String {
        switch liveAccount.accountType {
        case .goal:   return "Goal"
        case .limit:  return "Limit"
        case .debt:   return "Payoff"
        default:      return "Target"
        }
    }
    
}

// MARK: - Helper View

/// A consistent row format for displaying labeled monetary values.
struct StatRow: View {
    let title: String
    let value: Decimal
    let symbol: String
    var color: Color = .primary
    
    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Text(value.formattedCurrency(symbol: symbol))
                .font(.rowAmount)
                .foregroundColor(color)
        }
    }
}
