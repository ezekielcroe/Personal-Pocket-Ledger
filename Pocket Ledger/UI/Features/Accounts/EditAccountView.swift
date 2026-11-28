import SwiftUI

struct EditAccountView: View {
    @EnvironmentObject var accountStore: AccountStore
    @EnvironmentObject var transactionStore: TransactionStore
    @Environment(\.dismiss) var dismiss
    var account: Account
    
    @State private var name: String
    @State private var initialAmountString: String
    @State private var targetAmountString: String
    @State private var hasTargetDate: Bool
    @State private var targetDate: Date
    @State private var paymentFrequency: PaymentFrequency
    
    @AppStorage("currencySymbol") private var currencySymbol: String = "$"
    
    // MARK: - Focus State
    enum Field: Hashable {
        case name
        case amount
        case target
    }
    
    @FocusState private var focusedField: Field?

    init(account: Account) {
        self.account = account
        _name = State(initialValue: account.name)
        
        _initialAmountString = State(initialValue: Formatters.plainAmount(account.initialAmount))
        
        if let target = account.targetAmount {
            _targetAmountString = State(initialValue: Formatters.plainAmount(target))
        } else {
            _targetAmountString = State(initialValue: "")
        }
        
        _hasTargetDate = State(initialValue: account.targetDate != nil)
        _targetDate = State(initialValue: account.targetDate ?? Calendar.current.date(byAdding: .year, value: 1, to: Date()) ?? Date())
        _paymentFrequency = State(initialValue: account.paymentFrequency ?? .monthly)
    }

    var body: some View {
        NavigationStack {
            Form {
                // SECTION 1: Account Type (Read-Only)
                Section(footer: Text("Account type cannot be changed after creation. Create a new account if you need a different type.")) {
                    HStack {
                        Image(systemName: account.accountType.icon)
                            .foregroundColor(account.accountType.color)
                        Text(account.accountType.displayName)
                            .foregroundColor(account.accountType.color)
                        Spacer()
                    }
                }
                
                // SECTION 2: Account Details
                Section(header: Text("Account Details")) {
                    LabeledContent("Name") {
                        TextField("e.g. Main Checking", text: $name)
                            .multilineTextAlignment(.trailing)
                            .submitLabel(.next)
                            .focused($focusedField, equals: .name)
                            .onSubmit {
                                focusedField = .amount
                            }
                    }

                    HStack {
                        Text("Starting Balance")
                        Spacer()
                        TextField("0.00", text: $initialAmountString)
                            .keyboardType(.numbersAndPunctuation)
                            .multilineTextAlignment(.trailing)
                            .focused($focusedField, equals: .amount)
                            .onSubmit {
                                focusedField = .target
                            }
                    }
                }
                
                // SECTION 3: Target Amount
                Section(header: Text(targetSectionHeader), footer: Text(targetSectionFooter)) {
                    HStack {
                        Text("Target")
                        Spacer()
                        TextField(targetPlaceholder, text: $targetAmountString)
                            .keyboardType(.numbersAndPunctuation)
                            .multilineTextAlignment(.trailing)
                            .focused($focusedField, equals: .target)
                            .onSubmit {
                                saveChanges()
                            }
                    }
                }
                
                // SECTION 4: Payment/Contribution Plan
                if shouldShowInstallmentSection {
                    Section(header: Text(installmentSectionHeader), footer: Text(installmentSectionFooter)) {
                        Toggle("Set \(account.isCredit ? "Payment" : "Contribution") Plan", isOn: $hasTargetDate)
                        
                        if hasTargetDate {
                            DatePicker("Target Date",
                                     selection: $targetDate,
                                     in: Date()...,
                                     displayedComponents: .date)
                            
                            Picker("Frequency", selection: $paymentFrequency) {
                                ForEach(PaymentFrequency.allCases) { frequency in
                                    Text(frequency.rawValue).tag(frequency)
                                }
                            }
                            
                            // Preview calculation
                            if let preview = calculatePreview() {
                                VStack(alignment: .leading, spacing: 8) {
                                    Divider()
                                    
                                    HStack {
                                        Image(systemName: "calendar")
                                            .foregroundStyle(.tint)
                                        Text("Updated Plan")
                                            .font(.subheadline)
                                            .fontWeight(.semibold)
                                    }
                                    
                                    HStack {
                                        Text("Payments Remaining:")
                                        Spacer()
                                        Text("\(preview.periods)")
                                            .foregroundColor(.secondary)
                                    }
                                    .font(.caption)
                                    
                                    HStack {
                                        Text("Amount per \(paymentFrequency.rawValue.lowercased()):")
                                        Spacer()
                                        Text(preview.amountPerPeriod.formattedCurrency(symbol: currencySymbol))
                                            .monospacedDigit()
                                            .fontWeight(.semibold)
                                    }
                                    .font(.caption)
                                }
                                .padding(.vertical, 8)
                                .padding(.horizontal, 12)
                                .background(Color(.systemGray6))
                                .cornerRadius(8)
                            }
                        }
                    }
                }
                
                // SECTION 5: Current Status
                Section(header: Text("Current Status"), footer: Text("Current balance is calculated from your starting balance plus all transactions.")) {
                    HStack {
                        Text("Current Balance")
                        Spacer()
                        Text(accountStore.balance(for: account, transactions: transactionStore.transactions).formattedCurrency(symbol: currencySymbol))
                            .foregroundColor(currentBalanceColor)
                    }
                    
                    // Progress indicator
                    if let target = Decimal(string: targetAmountString), target > 0 {
                        HStack {
                            Text("Progress")
                            Spacer()
                            Text(progressText)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                }
            }
            .formToolbar(
                title: "Edit Account",
                canSave: canSave,
                onSave: {
                    saveChanges()
                },
                onCancel: {
                    dismiss()
                },
                disabledReason: name.trimmingCharacters(in: .whitespaces).isEmpty
                    ? "Enter an account name" : "Finish the starting balance calculation"
            )
        }
    }
    
    // MARK: - Computed Properties
    
    private var targetSectionHeader: String {
        switch account.accountType {
        case .debit:  return "Savings Goal (Optional)"
        case .goal:   return "Savings Goal"
        case .limit:  return "Spending Limit"
        case .debt:   return "Payoff Goal"
        }
    }
    
    private var targetSectionFooter: String {
        switch account.accountType {
        case .debit:
            return "Add a target to convert this into a Goal account for tracking savings progress."
        case .goal:
            return "Your savings target. Progress is tracked automatically."
        case .limit:
            return "Your spending limit. The balance counts everything spent and repaid since the account began; it doesn't reset each month."
        case .debt:
            return "Set to 0 to track paying off this debt. Set it higher to turn this into a Limit account."
        }
    }
    
    private var targetPlaceholder: String {
        switch account.accountType {
        case .debit, .goal: return "Target Amount"
        case .limit:       return "Limit"
        case .debt:         return "0"
        }
    }
    
    private var shouldShowInstallmentSection: Bool {
        switch account.accountType {
        case .goal, .debt:
            return true
        case .limit:
            return false
        case .debit:
            let target = MathParser.calculate(targetAmountString)
            return target > 0
        }
    }
    
    private var installmentSectionHeader: String {
        account.isCredit ? "Payment Plan (Optional)" : "Contribution Plan (Optional)"
    }
    
    private var installmentSectionFooter: String {
        switch account.accountType {
        case .goal:
            return "Set a target date to calculate how much you need to save each period to reach your goal."
        case .debt:
            return "Set a target date to calculate required payments to pay off this debt."
        default:
            return ""
        }
    }
    
    private var currentBalanceColor: Color {
        let balance = accountStore.balance(for: account, transactions: transactionStore.transactions)
        
        switch account.accountType {
        case .debit:
            return balance < 0 ? .problem : .primary
        case .limit:
            if let target = Decimal(string: targetAmountString), balance > target {
                return .problem
            }
            return .primary
        case .goal, .debt:
            return .primary
        }
    }
    
    private var progressText: String {
        let target = MathParser.calculate(targetAmountString)
        guard target > 0 else { return "" }
        
        let current = accountStore.balance(for: account, transactions: transactionStore.transactions)
        let percentage = (current / target) * 100
        
        let pctObj = percentage as NSDecimalNumber
        
        switch account.accountType {
        case .goal:
            if current >= target {
                return "Goal reached! 🎉"
            } else {
                return String(format: "%.0f%% of goal reached", pctObj.doubleValue)
            }
        case .limit:
            return String(format: "%.0f%% of limit used", pctObj.doubleValue)
        case .debt:
            return String(format: "%.0f%% of debt remaining", pctObj.doubleValue)
        default:
            return ""
        }
    }
    
    // MARK: - Validation
    
    private var canSave: Bool {
        let isNameValid = !name.trimmingCharacters(in: .whitespaces).isEmpty
        
        // Check if the current strings would actually produce numbers
        // This prevents saving if the user left a trailing operator like "100+"
        let amountValid = initialAmountString.isEmpty || initialAmountString.last?.isNumber == true
        
        return isNameValid && amountValid
    }
    
    // MARK: - Calculations
    
    private func calculatePreview() -> InstallmentPlan? {
        guard hasTargetDate else { return nil }
        return Account.installmentPlan(
            type: account.accountType,
            balance: accountStore.balance(for: account, transactions: transactionStore.transactions),
            target: MathParser.calculate(targetAmountString),
            frequency: paymentFrequency, targetDate: targetDate)
    }
    
    // MARK: - Actions
    
    private func saveChanges() {
        // 1. Validate mandatory fields
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }

        // 2. Resolve the starting balance
        // Ensure we aren't saving '0' just because of a parsing error
        let amount = MathParser.calculate(initialAmountString)
        
        // 3. Resolve the target amount logic
        let targetRaw = MathParser.calculate(targetAmountString)
        let target: Decimal?
        
        if targetAmountString.trimmingCharacters(in: .whitespaces).isEmpty {
            // Explicitly empty means no target/goal
            target = nil
        } else if account.accountType == .debt {
            // For debt, 0 is a valid payoff goal
            target = targetRaw
        } else {
            // For Savings/Goal: if value is 0 or less, treat as no goal
            target = targetRaw > 0 ? targetRaw : nil
        }
        
        // 4. Commit updates
        accountStore.updateAccount(
            id: account.id,
            name: name,
            initialAmount: amount,
            targetAmount: target,
            targetDate: hasTargetDate ? targetDate : nil,
            paymentFrequency: hasTargetDate ? paymentFrequency : nil
        )
        
        dismiss()
    }
    
}
