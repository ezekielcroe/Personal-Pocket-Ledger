//
//  AccountDetailView+Progress.swift
//  Pocket Ledger
//
//  Account detail: the balance, progress towards the target, and the
//  payment plan.
//

import SwiftUI

extension AccountDetailView {

    // MARK: - Balance Section
    
    @ViewBuilder
    var balanceSection: some View {
        Section {
            VStack(spacing: 12) {
                // Account Type Badge
                HStack(spacing: 8) {
                    AccountTypeIcon(type: liveAccount.accountType, size: 24)
                    Text(liveAccount.accountType.displayName)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                
                // Current Balance
                VStack(alignment: .leading, spacing: 4) {
                    Text(balanceLabel)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    Text(accountStore.balance(for: liveAccount, transactions: transactionStore.transactions).formattedCurrency(symbol: currencySymbol))
                        .font(.heroAmount)
                        .foregroundColor(liveAccount.balanceColor(accountStore.balance(for: liveAccount, transactions: transactionStore.transactions)))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                
                // Context-specific subtitle
                if let subtitle = balanceSubtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.vertical, 8)
        }
    }
    
    // MARK: - Target Progress Section
    
    @ViewBuilder
    var targetProgressSection: some View {
        if let target = liveAccount.targetAmount, target > 0 {
            Section(header: Text(progressSectionTitle)) {
                VStack(spacing: 16) {
                    // Progress Bar
                    progressBar(current: accountStore.balance(for: liveAccount, transactions: transactionStore.transactions), target: target)
                    
                    // Progress Stats
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(currentAmountLabel)
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Text(accountStore.balance(for: liveAccount, transactions: transactionStore.transactions).formattedCurrency(symbol: currencySymbol))
                                .font(.headline)
                        }
                        
                        Spacer()
                        
                        VStack(alignment: .trailing, spacing: 4) {
                            Text(targetAmountLabel)
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Text(target.formattedCurrency(symbol: currencySymbol))
                                .font(.headline)
                        }
                    }
                    
                    // Status Badge
                    statusBadge(current: accountStore.balance(for: liveAccount, transactions: transactionStore.transactions), target: target)
                }
                .padding(.vertical, 8)
            }
        } else if liveAccount.accountType == .debt {
            // Debt account with target = 0 or nil
            Section(header: Text("Paying It Off")) {
                VStack(spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Still Owed")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Text(accountStore.balance(for: liveAccount, transactions: transactionStore.transactions).formattedCurrency(symbol: currencySymbol))
                                .font(.headline)
                        }
                        
                        Spacer()
                        
                        VStack(alignment: .trailing, spacing: 4) {
                            Text("Goal")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Text(Decimal.zero.formattedCurrency(symbol: currencySymbol))
                                .font(.headline)
                        }
                    }
                    
                    // Paid down from the starting balance.
                    if let progress = liveAccount.progress(balance: accountStore.balance(for: liveAccount, transactions: transactionStore.transactions)) {
                        ProgressView(value: progress)
                            .tint(liveAccount.accountType.color)
                            .accessibilityLabel("Paid off")
                            .accessibilityValue("\(Int((progress * 100).rounded(.down))) percent")
                    }

                    if accountStore.balance(for: liveAccount, transactions: transactionStore.transactions) > 0 {
                        Text("Add a target date in Edit to see what to pay each month.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        Label("Paid Off", systemImage: "checkmark.seal.fill")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Color.confirmed)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.vertical, 8)
            }
        }
    }
    
    // MARK: - Installment Calculator Section
    
    @ViewBuilder
    var installmentCalculatorSection: some View {
        if let targetDate = liveAccount.targetDate,
           let frequency = liveAccount.paymentFrequency {
            
            Section(header: Text(liveAccount.accountType == .goal ? "Savings plan" : "Payment plan")) {
                VStack(spacing: 12) {
                    // Target Date
                    HStack {
                        Text("Target Date")
                        Spacer()
                        Text(targetDate, style: .date)
                            .foregroundColor(.secondary)
                    }
                    
                    Divider()
                    
                    // Frequency
                    HStack {
                        Text("How Often")
                        Spacer()
                        Text(frequency.rawValue)
                            .foregroundColor(.secondary)
                    }
                    
                    Divider()
                    
                    // Calculations
                    if let installment = calculateInstallment() {
                        VStack(spacing: 8) {
                            HStack {
                                Text("Payments Left")
                                Spacer()
                                Text("\(installment.periods)")
                                    .fontWeight(.semibold)
                            }
                            
                            HStack {
                                Text("Required per \(frequency.rawValue.lowercased())")
                                Spacer()
                                Text(installment.amountPerPeriod.formattedCurrency(symbol: currencySymbol))
                                    .font(.headline.monospacedDigit())
                            }
                        }
                        .padding(.top, 4)
                    }
                }
            }
        }
    }
    

    // MARK: - Helper Views
        
        private func progressBar(current: Decimal, target: Decimal) -> some View {
            ProgressView(value: progressFraction(current: current, target: target))
                .tint(progressBarColor(current: current, target: target))
                .accessibilityLabel(progressSectionTitle)
                .accessibilityValue("\(calculatePercent(current: current, target: target)) percent")
        }

        @ViewBuilder
        private func statusBadge(current: Decimal, target: Decimal) -> some View {
            switch liveAccount.accountType {
            case .limit:
                let remaining = target - current
                if remaining >= 0 {
                    Text("\(remaining.formattedCurrency(symbol: currencySymbol)) left to spend, \(calculatePercent(current: current, target: target))% used")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Label("Over the limit by \((remaining * -1).formattedCurrency(symbol: currencySymbol))",
                          systemImage: "exclamationmark.circle.fill")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.problem)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

            case .goal:
                if current >= target {
                    Label("Goal Reached", systemImage: "checkmark.seal.fill")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.confirmed)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text("\((target - current).formattedCurrency(symbol: currencySymbol)) to go, \(calculatePercent(current: current, target: target))% saved")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

            default:
                EmptyView()
            }
        }

        // Helper to calculate integer percentage from Decimals
        private func calculatePercent(current: Decimal, target: Decimal) -> Int {
            guard target != 0 else { return 0 }
            let fraction = (current / target) as NSDecimalNumber
            return Int(fraction.doubleValue * 100)
        }

    // MARK: - Progress Bar Helpers

    func progressFraction(current: Decimal, target: Decimal) -> Double {
        guard target != 0 else { return 0 }
        let fraction = ((current / target) as NSDecimalNumber).doubleValue
        return min(max(fraction, 0), 1)
    }

    /// The type's colour while on track; red only once a Limit is over.
    private func progressBarColor(current: Decimal, target: Decimal) -> Color {
        if liveAccount.accountType == .limit, current > target { return .problem }
        return liveAccount.accountType.color
    }

    // MARK: - Installment Calculation
    
    func calculateInstallment() -> InstallmentPlan? {
        guard let targetDate = liveAccount.targetDate, let frequency = liveAccount.paymentFrequency else {
            return nil
        }
        return Account.installmentPlan(
            type: liveAccount.accountType,
            balance: accountStore.balance(for: liveAccount, transactions: transactionStore.transactions),
            target: liveAccount.targetAmount, frequency: frequency, targetDate: targetDate)
    }
    
}
