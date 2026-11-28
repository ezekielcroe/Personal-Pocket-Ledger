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
        Section(header: Text("This Month and Average"), footer: fiscalRangeFooter) {
            let monthlyTotals = calculateCurrentMonthTotals()
            let stats = FinancialCalculator.stats(for: liveAccount, in: transactionStore.transactions)
            
            // This Period Stats
            switch liveAccount.accountType {
            case .debit, .goal:
                StatRow(title: "Money In This Month",
                       value: monthlyTotals.inflow,
                       symbol: currencySymbol,
                       color: .moneyIn)
                StatRow(title: "Money Out This Month",
                       value: monthlyTotals.outflow,
                       symbol: currencySymbol,
                       color: .moneyOut)
                
            case .limit:
                StatRow(title: "Spent This Month",
                       value: monthlyTotals.outflow,
                       symbol: currencySymbol,
                       color: .moneyOut)
                if let target = liveAccount.targetAmount {
                    StatRow(title: "Limit",
                           value: target,
                           symbol: currencySymbol,
                           color: .primary)
                }
                
            case .debt:
                StatRow(title: "Paid This Month",
                       value: monthlyTotals.inflow,
                       symbol: currencySymbol,
                       color: .moneyIn)
                StatRow(title: "New Charges This Month",
                       value: monthlyTotals.outflow,
                       symbol: currencySymbol,
                       color: .moneyOut)
            }

            // Average Stats (a Divider here rendered as an empty list row)
            switch liveAccount.accountType {
            case .debit, .goal:
                StatRow(title: "Average Money In per Month",
                       value: stats.monthlyInflow,
                       symbol: currencySymbol, color: .moneyIn)
                StatRow(title: "Average Money Out per Month",
                       value: stats.monthlyOutflow,
                       symbol: currencySymbol, color: .moneyOut)
                
            case .limit:
                StatRow(title: "Average Spent per Month",
                       value: stats.monthlyOutflow,
                       symbol: currencySymbol, color: .moneyOut)
                
            case .debt:
                StatRow(title: "Average Paid per Month",
                       value: stats.monthlyInflow,
                       symbol: currencySymbol, color: .moneyIn)
                StatRow(title: "Average New Charges per Month",
                       value: stats.monthlyOutflow,
                       symbol: currencySymbol, color: .moneyOut)
            }
        }
    }
    
    // MARK: - Recent Transactions Section
    
    @ViewBuilder
    var recentTransactionsSection: some View {
        Section(header: Text("Latest Transactions")) {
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
                            .foregroundStyle(.secondary)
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
                        withMotion {
                            accountStore.unarchiveAccount(liveAccount)
                        }
                    } label: {
                        Label("Unarchive Account", systemImage: "arrow.uturn.backward")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .padding(.top, 4)
                }
                .padding(.vertical, 8)
            } else {
                // Archiving is reversible, so it isn't styled as destructive.
                Button {
                    withMotion {
                        accountStore.archiveAccount(liveAccount)
                    }
                } label: {
                    Label("Archive Account", systemImage: "archivebox")
                }
            }
        }
    }
    
    var archiveFooter: Text? {
        if !liveAccount.isArchived {
            return Text("Hides this account from the main list. Its history stays, and you can unarchive it at any time.")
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
