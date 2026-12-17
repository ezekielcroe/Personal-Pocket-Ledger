import SwiftUI

/// One transaction's details, with Edit, Duplicate and Delete. It's opened
/// from the Transactions list, an account, a group or an Insights
/// breakdown, so it carries its own actions rather than relying on the
/// screen that opened it.
struct TransactionDetailView: View {
    @EnvironmentObject var accountStore: AccountStore
    @EnvironmentObject var transactionStore: TransactionStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("currencySymbol") private var currencySymbol: String = "$"
    private let opened: Transaction

    @State private var isEditing = false
    @State private var isDuplicating = false
    @State private var transactionToDelete: Transaction?

    init(transaction: Transaction) {
        self.opened = transaction
    }

    /// The stored version, so an edit shows here straight away.
    private var transaction: Transaction {
        transactionStore.transactions.first { $0.id == opened.id } ?? opened
    }

    var body: some View {
        List {
            // Header Section: Amount and Date
            Section {
                VStack(alignment: .center, spacing: 8) {
                    // Badge
                    Label(displayType, systemImage: MoneyDirection(transaction).arrow ?? "arrow.left.arrow.right")
                        .font(.subheadline)
                        .foregroundStyle(MoneyDirection(transaction).color)

                    // Amount
                    Text("\(isTransfer ? "" : (transaction.type == .inflow ? "+" : "−"))\(transaction.amount.formattedCurrency(symbol: currencySymbol))")
                        .font(.heroAmount)
                        .foregroundStyle(MoneyDirection(transaction).color)
                    
                    Text(transaction.date.formatted(date: .long, time: .shortened))
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical)
            }
            .listRowBackground(Color.clear)

            // Core Details
            Section(header: Text("Details")) {
                if let partner = transferPartner {
                    let fromLeg = transaction.type == .outflow ? transaction : partner
                    let toLeg = transaction.type == .outflow ? partner : transaction
                    DetailRow(label: "From", value: accountName(for: fromLeg.accountID))
                    DetailRow(label: "To", value: accountName(for: toLeg.accountID))
                } else {
                    DetailRow(label: "Account", value: accountName(for: transaction.accountID))
                    DetailRow(label: "Category", value: categoryName)
                }
                
                if !transaction.who.isEmpty {
                    DetailRow(label: "Who", value: DetailFields.text(of: transaction.who))
                }
                if !transaction.place.isEmpty {
                    DetailRow(label: "Place", value: transaction.place)
                }
                if !transaction.tags.isEmpty {
                    DetailRow(label: "Tags", value: DetailFields.text(of: transaction.tags))
                }
                if !transaction.remark.isEmpty {
                    DetailRow(label: "Note", value: transaction.remark)
                }
                
                if transaction.isOutlier {
                    HStack {
                        Text("Outlier")
                        Spacer()
                        Image(systemName: "checkmark")
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("Yes")
                    }
                }
            }
            
            // Metadata
            Section(header: Text("Metadata")) {
                DetailRow(label: "ID", value: transaction.id.uuidString)
                        .font(.caption)
                        .foregroundColor(.secondary)
            }
        }
        .navigationTitle("Details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button { isDuplicating = true } label: {
                    Label("Duplicate", systemImage: "plus.square.on.square")
                }
                Button(role: .destructive) { transactionToDelete = transaction } label: {
                    Label("Delete", systemImage: "trash")
                }
                Button("Edit") { isEditing = true }
            }
        }
        .sheet(isPresented: $isEditing) {
            AddTransactionView(editingTransaction: transaction)
        }
        .sheet(isPresented: $isDuplicating) {
            AddTransactionView(duplicatingTransaction: transaction)
        }
        .confirmingDeletion(of: $transactionToDelete) { transaction in
            DetailFields.primaryText(of: transaction).isEmpty
                ? "Delete This \(transaction.amount.formattedCurrency(symbol: currencySymbol)) Transaction?"
                : "Delete “\(DetailFields.primaryText(of: transaction))”?"
        } message: { transaction in
            transaction.linkedTransactionID == nil
                ? "This can't be undone."
                : "Both sides of this transfer are deleted. This can't be undone."
        } delete: { transaction in
            transactionStore.deleteTransaction(transaction)
            dismiss()
        }
    }

    // MARK: - Helpers
    
    private func accountName(for id: UUID) -> String {
        accountStore.accounts.first(where: { $0.id == id })?.name ?? "Unknown"
    }
    
    private var categoryName: String {
        guard let category = transactionStore.categories.first(where: { $0.id == transaction.categoryID }) else {
            return "Unknown"
        }
        return category.emoji.isEmpty ? category.name : "\(category.emoji) \(category.name)"
    }
    
    private var transferPartner: Transaction? {
        guard let id = transaction.linkedTransactionID else { return nil }
        return transactionStore.transactions.first { $0.id == id }
    }
    
    // Display Logic for Transfers
    private var isTransfer: Bool { transaction.linkedTransactionID != nil }
    
    private var displayType: String {
        if isTransfer { return "Transfer" }
        return transaction.type == .inflow ? "Money In" : "Money Out"
    }

}

/// A simple helper row for key-value pairs
struct DetailRow: View {
    let label: String
    let value: String
    
    var body: some View {
        HStack {
            Text(label)
                .foregroundColor(.primary)
            Spacer()
            Text(value)
                .foregroundColor(.secondary)
        }
    }
}
