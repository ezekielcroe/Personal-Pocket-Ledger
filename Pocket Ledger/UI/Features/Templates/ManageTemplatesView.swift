//
//  ManageTemplatesView.swift
//  Pocket Ledger
//
//  Every template in one list, for renaming, reminders and deleting.
//  Reached from More and from the Add tab's toolbar. Using a template
//  happens in the Add tab, under its account.
//
//  Templates that can't sit under an account (saved before an account was
//  required, or whose account was archived or changed type) come first, so
//  they get one.
//

import SwiftUI

struct ManageTemplatesView: View {
    @EnvironmentObject var accountStore: AccountStore
    @EnvironmentObject var transactionStore: TransactionStore

    @State private var templateToEdit: TransactionTemplate?
    @State private var templateToDelete: TransactionTemplate?
    @State private var searchText = ""

    private var matching: [TransactionTemplate] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        let all = transactionStore.templates
        guard !query.isEmpty else { return all }
        return all.filter { template in
            template.name.localizedCaseInsensitiveContains(query)
                || (accountName(for: template.accountID) ?? "").localizedCaseInsensitiveContains(query)
                || (categoryName(for: template.categoryID) ?? "").localizedCaseInsensitiveContains(query)
        }
    }

    private var needingAccount: [TransactionTemplate] {
        EntryChoices.templatesNeedingAccount(matching, accounts: accountStore.accounts)
    }

    private func placed(_ type: TransactionType) -> [TransactionTemplate] {
        matching
            .filter { $0.type == type && EntryChoices.hasUsableAccount($0, accounts: accountStore.accounts) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        List {
            if transactionStore.templates.isEmpty {
                Section {
                    Text("No templates yet. In the Add tab, fill in a transaction and choose Save as Template from the … menu.")
                        .foregroundColor(.secondary)
                }
            } else if matching.isEmpty {
                Section {
                    Text("No templates match “\(searchText)”.")
                        .foregroundColor(.secondary)
                }
            } else {
                if !needingAccount.isEmpty {
                    Section {
                        ForEach(needingAccount) { row($0) }
                    } header: {
                        Label("Needs an Account", systemImage: "exclamationmark.circle.fill")
                            .foregroundStyle(Color.caution)
                    } footer: {
                        Text("These can't appear in the Add tab until they have an account their type allows. Tap one to choose it.")
                    }
                }
                ForEach(TransactionType.allCases) { type in
                    let templates = placed(type)
                    if !templates.isEmpty {
                        Section(type.rawValue.capitalized) {
                            ForEach(templates) { row($0) }
                        }
                    }
                }
            }
        }
        .searchable(text: $searchText, prompt: "Search templates")
        .frame(maxWidth: 720)
        .frame(maxWidth: .infinity)
        .navigationTitle("Templates")
        .sheet(item: $templateToEdit) { template in
            EditTemplateView(template: template)
        }
        .confirmingTemplateDeletion($templateToDelete, store: transactionStore)
    }

    private func row(_ template: TransactionTemplate) -> some View {
        Button {
            templateToEdit = template
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(template.name)
                        .foregroundColor(.primary)
                    Text(detail(for: template))
                        .font(.caption)
                        .foregroundColor(.secondary)
                    if let schedule = template.reminderSchedule {
                        Label(schedule.summary, systemImage: "bell")
                            .font(.caption)
                            .foregroundColor(.secondary)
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
        .accessibilityHint("Edits the template")
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                templateToDelete = template
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    /// "Main Checking · Food", or why it needs an account.
    private func detail(for template: TransactionTemplate) -> String {
        var parts: [String] = []
        if let account = accountStore.accounts.first(where: { $0.id == template.accountID }) {
            parts.append(account.isArchived ? "\(account.name) (archived)" : account.name)
        } else {
            parts.append("No account")
        }
        if template.type == .transfer {
            if let target = accountName(for: template.transferTargetAccountID) { parts.append("to \(target)") }
        } else if let category = categoryName(for: template.categoryID) {
            parts.append(category)
        }
        return parts.joined(separator: " · ")
    }

    private func accountName(for id: UUID?) -> String? {
        guard let id else { return nil }
        return accountStore.accounts.first { $0.id == id }?.name
    }

    private func categoryName(for id: UUID?) -> String? {
        guard let id else { return nil }
        return transactionStore.categories.first { $0.id == id }?.name
    }
}
