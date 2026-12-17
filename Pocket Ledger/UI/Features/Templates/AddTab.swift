//
//  AddTab.swift
//  Pocket Ledger
//
//  The Add tab: where every new transaction starts. Pick a type, then an
//  account (each account a card, its templates listed under it), and the
//  form opens with both settled, so it's only amount, category and
//  details. On a wide screen the latest transactions sit beside the cards,
//  so what you add appears next to where you added it.
//
//  Edits and duplicates still open the form from the transaction itself.
//

import SwiftUI

struct AddTab: View {
    @EnvironmentObject var accountStore: AccountStore
    @EnvironmentObject var transactionStore: TransactionStore
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Binding var showAddAccount: Bool

    /// The type last chosen, so a run of outflows doesn't need re-picking.
    @AppStorage("addTabType") private var typeRaw = TransactionType.outflow.rawValue

    @State private var entry: Entry?
    @State private var templateToEdit: TransactionTemplate?
    @State private var templateToDelete: TransactionTemplate?
    @State private var showsManageTemplates = false

    /// What the form opens with.
    struct Entry: Identifiable {
        let id = UUID()
        let type: TransactionType
        let accountID: UUID
        let template: TransactionTemplate?
    }

    private var type: TransactionType { TransactionType(rawValue: typeRaw) ?? .outflow }

    private var accounts: [Account] {
        EntryChoices.sourceAccounts(for: type, in: accountStore.accounts)
    }

    private var templatesNeedingAccount: [TransactionTemplate] {
        EntryChoices.templatesNeedingAccount(transactionStore.templates, accounts: accountStore.accounts)
    }

    var body: some View {
        NavigationStack {
            Group {
                if horizontalSizeClass == .regular {
                    HStack(spacing: 0) {
                        chooser
                            .frame(maxWidth: 520)
                        Divider()
                        LatestTransactionsColumn()
                    }
                } else {
                    chooser
                }
            }
            .navigationTitle("Add")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showsManageTemplates = true
                    } label: {
                        Label("Manage Templates", systemImage: "doc.on.doc")
                    }
                }
            }
            .navigationDestination(isPresented: $showsManageTemplates) {
                ManageTemplatesView()
            }
            .sheet(item: $entry) { entry in
                AddTransactionView(initialType: entry.type, template: entry.template, accountID: entry.accountID)
            }
            .sheet(item: $templateToEdit) { template in
                EditTemplateView(template: template)
            }
            .confirmingTemplateDeletion($templateToDelete, store: transactionStore)
        }
    }

    // MARK: - Chooser

    private var chooser: some View {
        List {
            Section {
                Picker("Type", selection: $typeRaw) {
                    ForEach(TransactionType.allCases) { type in
                        Text(type.rawValue.capitalized).tag(type.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                Text(typeExplanation)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .listRowSeparator(.hidden)
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))

            if !templatesNeedingAccount.isEmpty {
                Section {
                    Button {
                        showsManageTemplates = true
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "exclamationmark.circle.fill")
                                .foregroundStyle(Color.caution)
                            Text("\(templatesNeedingAccount.count) template\(templatesNeedingAccount.count == 1 ? " needs" : "s need") an account")
                                .foregroundColor(.primary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .frame(minHeight: 44)
                    }
                    .accessibilityHint("Opens Manage Templates")
                }
            }

            if accountStore.accounts.filter({ !$0.isArchived }).isEmpty {
                Section {
                    ContentUnavailableView {
                        Label("No Accounts Yet", systemImage: "building.columns")
                    } description: {
                        Text("Every transaction belongs to an account. Add the account it comes from or goes into first.")
                    } actions: {
                        Button("Add Account") { showAddAccount = true }
                            .buttonStyle(.borderedProminent)
                    }
                }
            } else if accounts.isEmpty {
                Section {
                    Text(noAccountsText)
                        .foregroundColor(.secondary)
                }
            } else {
                ForEach(accounts) { account in
                    accountCard(account)
                }
            }
        }
        .listStyle(.insetGrouped)
        .animation(.default, value: typeRaw)
    }

    private var typeExplanation: String {
        switch type {
        case .inflow:   return "Money coming in. Choose the account it lands in."
        case .outflow:  return "Money going out. Choose the account it's paid from."
        case .transfer: return "Money moving between your accounts. Choose where it comes from; the form asks where it goes."
        }
    }

    private var noAccountsText: String {
        switch type {
        case .outflow:  return "Spending can't come straight from Goal or Debt accounts. Add a Debit or Limit account, or transfer out of a Goal first."
        case .transfer: return "Transfers can't start from a Debt account. Add a Debit, Limit or Goal account first."
        case .inflow:   return "There are no active accounts."
        }
    }

    // MARK: - Account Card

    /// The account, then its templates for this type. Tapping either opens
    /// the form.
    private func accountCard(_ account: Account) -> some View {
        let templates = EntryChoices.templates(transactionStore.templates, type: type, accountID: account.id)
        return Section {
            Button {
                entry = Entry(type: type, accountID: account.id, template: nil)
            } label: {
                HStack(spacing: 12) {
                    AccountRow(account: account)
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens a new \(type.rawValue) from \(account.name)")

            ForEach(templates) { template in
                templateRow(template, account: account)
            }
        }
    }

    private func templateRow(_ template: TransactionTemplate, account: Account) -> some View {
        Button {
            entry = Entry(type: type, accountID: account.id, template: template)
        } label: {
            HStack(spacing: 12) {
                Text(categoryEmoji(template) ?? "")
                    .frame(width: 32)
                    .overlay {
                        if categoryEmoji(template) == nil {
                            Image(systemName: "doc.on.doc")
                                .foregroundColor(.secondary)
                        }
                    }
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(template.name)
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    if let detail = templateDetail(template) {
                        Text(detail)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Template: \(template.name)")
        .swipeActions(edge: .leading) {
            Button {
                templateToEdit = template
            } label: {
                Label("Edit", systemImage: "pencil")
            }
            .tint(.accentColor)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                templateToDelete = template
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    private func categoryEmoji(_ template: TransactionTemplate) -> String? {
        guard template.type != .transfer, let id = template.categoryID else { return nil }
        return transactionStore.categories.first { $0.id == id }?.emoji
    }

    /// "Food · Every month on the 1st", "To Laptop Fund".
    private func templateDetail(_ template: TransactionTemplate) -> String? {
        var parts: [String] = []
        if template.type == .transfer {
            if let target = accountStore.accounts.first(where: { $0.id == template.transferTargetAccountID }) {
                parts.append("To \(target.name)")
            }
        } else if let id = template.categoryID,
                  let category = transactionStore.categories.first(where: { $0.id == id }) {
            parts.append(category.name)
        }
        if let schedule = template.reminderSchedule {
            parts.append(schedule.summary)
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

// MARK: - Latest Transactions

/// Wide screens: the most recent transactions beside the account cards.
/// Tapping one opens it for editing.
struct LatestTransactionsColumn: View {
    @EnvironmentObject var transactionStore: TransactionStore
    @State private var transactionToEdit: Transaction?

    private var latest: [Transaction] {
        let now = Date()
        return transactionStore.transactions
            .filter { $0.date <= now }
            .sorted { $0.date > $1.date }
            .prefix(25)
            .map { $0 }
    }

    var body: some View {
        List {
            Section {
                if latest.isEmpty {
                    Text("Nothing recorded yet.")
                        .foregroundColor(.secondary)
                } else {
                    ForEach(latest) { transaction in
                        Button {
                            transactionToEdit = transaction
                        } label: {
                            HStack {
                                TransactionRow(transaction: transaction)
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            } header: {
                Text("Latest")
            }
        }
        .listStyle(.insetGrouped)
        .sheet(item: $transactionToEdit) { transaction in
            AddTransactionView(editingTransaction: transaction)
        }
    }
}

// MARK: - Template Deletion

extension View {
    /// The one delete confirmation for templates, used by the Add tab and
    /// Manage Templates.
    func confirmingTemplateDeletion(_ template: Binding<TransactionTemplate?>,
                                    store: TransactionStore) -> some View {
        confirmingDeletion(of: template) { template in
            "Delete “\(template.name)”?"
        } message: { template in
            template.reminderSchedule == nil
                ? "Transactions you recorded from it aren't affected."
                : "Its reminder stops too. Transactions you recorded from it aren't affected."
        } delete: { template in
            store.removeTemplate(template)
        }
    }
}
