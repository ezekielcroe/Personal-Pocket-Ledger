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
                HStack {
                    Image(systemName: liveAccount.accountType.icon)
                        .foregroundColor(liveAccount.accountType.color)
                    Text(liveAccount.accountType.displayName)
                        .font(.subheadline)
                        .foregroundColor(liveAccount.accountType.color)
                    Spacer()
                }
                
                // Current Balance
                VStack(alignment: .leading, spacing: 4) {
                    Text(balanceLabel)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    Text(accountStore.balance(for: liveAccount, transactions: transactionStore.transactions).formattedCurrency(symbol: currencySymbol))
                        .font(.system(size: 36, weight: .bold, design: .rounded))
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
            Section(header: Text("Debt Tracking")) {
                VStack(spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Current Debt")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Text(accountStore.balance(for: liveAccount, transactions: transactionStore.transactions).formattedCurrency(symbol: currencySymbol))
                                .font(.headline)
                        }
                        
                        Spacer()
                        
                        VStack(alignment: .trailing, spacing: 4) {
                            Text("Payoff Goal")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Text(Decimal.zero.formattedCurrency(symbol: currencySymbol))
                                .font(.headline)
                        }
                    }
                    
                    if accountStore.balance(for: liveAccount, transactions: transactionStore.transactions) > 0 {
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.orange)
                            Text("Set a target date to calculate payment plan")
                                .font(.caption)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(8)
                        .background(Color.orange.opacity(0.1))
                        .cornerRadius(8)
                    } else {
                        HStack {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                            Text("Debt paid off! 🎉")
                                .font(.subheadline)
                                .fontWeight(.medium)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(8)
                        .background(Color.green.opacity(0.1))
                        .cornerRadius(8)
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
            
            Section(header: Text(liveAccount.accountType == .goal ? "Savings Plan" : "Payment Plan")) {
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
                        Text("Payment Frequency")
                        Spacer()
                        Text(frequency.rawValue)
                            .foregroundColor(.secondary)
                    }
                    
                    Divider()
                    
                    // Calculations
                    if let installment = calculateInstallment() {
                        VStack(spacing: 8) {
                            HStack {
                                Text("Payments Remaining")
                                Spacer()
                                Text("\(installment.periods)")
                                    .fontWeight(.semibold)
                            }
                            
                            HStack {
                                Text("Required per \(frequency.rawValue.lowercased())")
                                Spacer()
                                Text(installment.amountPerPeriod.formattedCurrency(symbol: currencySymbol))
                                    .font(.headline)
                                    .foregroundColor(liveAccount.accountType == .goal ? .blue : .orange)
                            }
                        }
                        .padding(.top, 4)
                    }
                }
            }
        }
    }
    

    // MARK: - Helper Views
        
        @ViewBuilder
        private func progressBar(current: Decimal, target: Decimal) -> some View {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.gray.opacity(0.2))
                        .frame(height: 12)
                    
                    RoundedRectangle(cornerRadius: 8)
                        .fill(progressBarColor(current: current, target: target))
                        .frame(width: progressBarWidth(current: current, target: target, totalWidth: geometry.size.width),
                               height: 12)
                }
            }
            .frame(height: 12)
        }
        
        @ViewBuilder
        private func statusBadge(current: Decimal, target: Decimal) -> some View {
            switch liveAccount.accountType {
            case .limit:
                let remaining = target - current
                HStack {
                    Image(systemName: remaining >= 0 ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundColor(remaining >= 0 ? .green : .red)
                    if remaining >= 0 {
                        Text("\(remaining.formattedCurrency(symbol: currencySymbol)) remaining (\(calculatePercent(current: current, target: target))% used)")
                    } else {
                        let overage = remaining * -1
                        Text("Over limit by \(overage.formattedCurrency(symbol: currencySymbol))")
                    }
                }
                .font(.subheadline)
                .fontWeight(.medium)
                .frame(maxWidth: .infinity)
                .padding(8)
                .background(remaining >= 0 ? Color.green.opacity(0.1) : Color.red.opacity(0.1))
                .cornerRadius(8)
                
            case .goal:
                if current >= target {
                    HStack {
                        Image(systemName: "star.fill")
                            .foregroundColor(.yellow)
                        Text("Goal reached! 🎉")
                    }
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .frame(maxWidth: .infinity)
                    .padding(8)
                    .background(Color.green.opacity(0.1))
                    .cornerRadius(8)
                } else {
                    let remaining = target - current
                    HStack {
                        Image(systemName: "arrow.up.circle.fill")
                            .foregroundColor(.blue)
                        Text("\(remaining.formattedCurrency(symbol: currencySymbol)) to go (\(calculatePercent(current: current, target: target))% saved)")
                    }
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .frame(maxWidth: .infinity)
                    .padding(8)
                    .background(Color.blue.opacity(0.1))
                    .cornerRadius(8)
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

    func progressBarWidth(current: Decimal, target: Decimal, totalWidth: CGFloat) -> CGFloat {
            guard target != 0 else { return 0 }
            let fraction = (current / target) as NSDecimalNumber
            let percentage = min(max(fraction.doubleValue, 0), 1.0)
            return totalWidth * CGFloat(percentage)
        }
        
        private func progressBarColor(current: Decimal, target: Decimal) -> Color {
            guard target != 0 else { return .blue }
            let fraction = (current / target) as NSDecimalNumber
            let percentage = fraction.doubleValue
            
            switch liveAccount.accountType {
            case .limit:
                if percentage > 1.0 { return .red }
                else if percentage > 0.9 { return .orange }
                else { return .green }
                
            case .goal:
                return percentage >= 1.0 ? .green : .blue
                
            case .debt:
                return .orange
                
            default:
                return .blue
            }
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
