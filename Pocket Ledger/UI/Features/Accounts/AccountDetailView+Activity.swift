//
//  AccountDetailView+Activity.swift
//  Pocket Ledger
//
//  Account detail: this period's figures, recent transactions and
//  archiving.
//

import SwiftUI

extension AccountDetailView {

    // MARK: - Statistics Section
    
    @ViewBuilder
    var statisticsSection: some View {
        Section(header: Text("Statistics"), footer: fiscalRangeFooter) {
            let monthlyTotals = calculateCurrentMonthTotals()
            let stats = FinancialCalculator.stats(for: liveAccount, in: transactionStore.transactions)
            
            // This Period Stats
            switch liveAccount.accountType {
            case .debit, .goal:
                StatRow(title: "Income (This Month)",
                       value: monthlyTotals.inflow,
                       symbol: currencySymbol,
                       color: .green)
                StatRow(title: "Expenses (This Month)",
                       value: monthlyTotals.outflow,
                       symbol: currencySymbol,
                       color: .red)
                
            case .limit:
                StatRow(title: "Spent (This Month)",
                       value: monthlyTotals.outflow,
                       symbol: currencySymbol,
                       color: .red)
                if let target = liveAccount.targetAmount {
                    StatRow(title: "Limit",
                           value: target,
                           symbol: currencySymbol,
                           color: .purple)
                }
                
            case .debt:
                StatRow(title: "Payments Made (This Month)",
                       value: monthlyTotals.inflow,
                       symbol: currencySymbol,
                       color: .green)
                StatRow(title: "New Charges (This Month)",
                       value: monthlyTotals.outflow,
                       symbol: currencySymbol,
                       color: .red)
            }
            
            Divider()
            
            // Average Stats
            switch liveAccount.accountType {
            case .debit, .goal:
                StatRow(title: "Avg Income / Month",
                       value: stats.monthlyInflow,
                       symbol: currencySymbol)
                StatRow(title: "Avg Expenses / Month",
                       value: stats.monthlyOutflow,
                       symbol: currencySymbol)
                
            case .limit:
                StatRow(title: "Avg Spending / Month",
                       value: stats.monthlyOutflow,
                       symbol: currencySymbol)
                
            case .debt:
                StatRow(title: "Avg Payment / Month",
                       value: stats.monthlyInflow,
                       symbol: currencySymbol)
                StatRow(title: "Avg New Charges / Month",
                       value: stats.monthlyOutflow,
                       symbol: currencySymbol)
            }
        }
    }
    
    // MARK: - Recent Transactions Section
    
    @ViewBuilder
    var recentTransactionsSection: some View {
        Section(header: Text("Recent Transactions (Last 20)")) {
            let recentTransactions = transactionStore.transactions
                .filter { $0.accountID == liveAccount.id }
                .sorted { $0.date > $1.date }
                .prefix(20)
            
            if recentTransactions.isEmpty {
                Text("No transactions yet")
                    .foregroundColor(.secondary)
            } else {
                ForEach(recentTransactions) { transaction in
                    NavigationLink(destination: TransactionDetailView(transaction: transaction)) {
                        TransactionRow(transaction: transaction)
                    }
                }
            }
        }
    }
    
    // MARK: - Archive Section
    
    @ViewBuilder
    var archiveSection: some View {
        Section(footer: archiveFooter) {
            if liveAccount.isArchived {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: "archivebox.fill")
                            .foregroundColor(.orange)
                        Text("This account is archived")
                            .font(.subheadline)
                            .fontWeight(.semibold)
                    }
                    
                    if let archivedDate = liveAccount.archivedDate {
                        Text("Archived on \(archivedDate.formatted(date: .long, time: .omitted))")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    Text("Archived accounts are hidden from the main accounts list but their transactions are still included in Insights.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    Button {
                        // Action wrapped in animation for instant visual feedback
                        withAnimation {
                            accountStore.unarchiveAccount(liveAccount)
                        }
                    } label: {
                        HStack {
                            Image(systemName: "arrow.uturn.backward.circle.fill")
                            Text("Unarchive Account")
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.blue)
                        .foregroundColor(.white)
                        .cornerRadius(12)
                    }
                    .padding(.top, 4)
                }
                .padding(.vertical, 8)
            } else {
                Button(role: .destructive) {
                    // Action wrapped in animation for instant visual feedback
                    withAnimation {
                        accountStore.archiveAccount(liveAccount)
                    }
                } label: {
                    HStack {
                        Image(systemName: "archivebox")
                        Text("Archive Account")
                    }
                }
            }
        }
    }
    
    var archiveFooter: Text? {
        if !liveAccount.isArchived {
            return Text("Archive this account to hide it from the main list. You can unarchive it anytime, and all transaction history will be preserved.")
        }
        return nil
    }
    

    // MARK: - View Helpers
    
    @ViewBuilder
    var fiscalRangeFooter: some View {
        if fiscalStartDay != 1 {
            let range = getCurrentFiscalRange()
            let rangeText = formatFiscalRange(range)
            Text("Current period: \(rangeText)")
        } else {
            EmptyView()
        }
    }

    func formatFiscalRange(_ range: DateInterval) -> String {
        Formatters.formatInterval(range)
    }
    
    func calculateCurrentMonthTotals() -> (inflow: Decimal, outflow: Decimal) {
        FinancialCalculator.flows(of: transactionStore.transactions.filter { $0.accountID == liveAccount.id },
                                  in: getCurrentFiscalRange())
    }

    func getCurrentFiscalRange() -> DateInterval {
        TimeRange.currentFiscalMonth(fiscalStartDay: fiscalStartDay)
    }
}
