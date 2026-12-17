import SwiftUI

struct AccountsListView: View {
    @EnvironmentObject var store: AccountStore
    @EnvironmentObject var transactionStore: TransactionStore
    @AppStorage("currencySymbol") private var currencySymbol: String = "$"
    
    // MARK: - Navigation State
    @Binding var globalAddAccountTrigger: Bool
    @Binding var globalAddGroupTrigger: Bool
    
    // Local State for Editing
    @State private var accountToEdit: Account?
    @State private var groupToEdit: AccountGroup? = nil
    @State private var groupToDelete: AccountGroup?
    @State private var accountToDelete: Account?
    
    @State private var showingReconcileSheet = false
    
    /// The account or group open in the detail column. On a wide screen
    /// (iPad, an unfolded iPhone Duo) it shows beside the list; on a narrow
    /// one the split view collapses and this drives a normal push.
    @State private var selection: AccountsRoute?
    /// Starts with the list showing. The automatic default hides it in a
    /// regular-width portrait window (an unfolded iPhone Duo held upright),
    /// leaving only the empty detail pane.
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    // MARK: - Expansion States
    @State private var isDebitExpanded = true
    @State private var isGoalsExpanded = true
    @State private var isLimitsExpanded = true
    @State private var isDebtsExpanded = true
    @State private var isGroupsExpanded = true
    @State private var isArchivedExpanded = false

    /// Active accounts of one type, A to Z.
    private func activeAccounts(of type: AccountType) -> [Account] {
        store.accounts
            .filter { $0.accountType == type && !$0.isArchived }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
    
    private var debitAccounts: [Account] { activeAccounts(of: .debit) }
    private var goalAccounts: [Account] { activeAccounts(of: .goal) }
    private var limitAccounts: [Account] { activeAccounts(of: .limit) }
    private var debtAccounts: [Account] { activeAccounts(of: .debt) }
    
    private var archivedAccounts: [Account] {
        store.accounts
            .filter { $0.isArchived }
            .sorted { ($0.archivedDate ?? Date.distantPast) > ($1.archivedDate ?? Date.distantPast) }
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            accountsList
                .navigationSplitViewColumnWidth(min: 320, ideal: 380, max: 480)
        } detail: {
            NavigationStack {
                detail
            }
        }
        .navigationSplitViewStyle(.balanced)    }
    
    @ViewBuilder
    private var detail: some View {
        switch selection {
        case .account(let id):
            if let account = store.accounts.first(where: { $0.id == id }) {
                AccountDetailView(account: account).id(id)
            } else {
                noSelection
            }
        case .group(let id):
            if let group = store.accountGroups.first(where: { $0.id == id }) {
                AccountGroupDetailView(group: group).id(id)
            } else {
                noSelection
            }
        case nil:
            noSelection
        }
    }
    
    private var noSelection: some View {
        ContentUnavailableView("No Account Selected",
                               systemImage: "building.columns",
                               description: Text("Choose an account or group to see its balance and history."))
    }
    
    private var accountsList: some View {
            List(selection: $selection) {
                if store.accounts.isEmpty && store.accountGroups.isEmpty {
                    ContentUnavailableView {
                        Label("No Accounts Yet", systemImage: "building.columns")
                    } description: {
                        Text("Add the accounts you actually have, such as a bank account, a credit card or a savings goal, so every transaction has a home.")
                    } actions: {
                        Button("Add Account") { globalAddAccountTrigger = true }
                            .buttonStyle(.borderedProminent)
                    }
                }

                // SECTION 1: DEBIT
                if !debitAccounts.isEmpty {
                    DisclosureGroup(
                        isExpanded: $isDebitExpanded,
                        content: { ForEach(debitAccounts) { accountRowLink(for: $0) } },
                        label: { headerLabel(title: "Debit Accounts", count: debitAccounts.count) }
                    )
                }

                // SECTION 2: GOALS
                if !goalAccounts.isEmpty {
                    DisclosureGroup(
                        isExpanded: $isGoalsExpanded,
                        content: { ForEach(goalAccounts) { accountRowLink(for: $0) } },
                        label: { headerLabel(title: "Goal Accounts", count: goalAccounts.count) }
                    )
                }
                
                // SECTION 3: LIMITS
                if !limitAccounts.isEmpty {
                    DisclosureGroup(
                        isExpanded: $isLimitsExpanded,
                        content: { ForEach(limitAccounts) { accountRowLink(for: $0) } },
                        label: { headerLabel(title: "Limit Accounts", count: limitAccounts.count) }
                    )
                }
                
                // SECTION 4: DEBTS
                if !debtAccounts.isEmpty {
                    DisclosureGroup(
                        isExpanded: $isDebtsExpanded,
                        content: { ForEach(debtAccounts) { accountRowLink(for: $0) } },
                        label: { headerLabel(title: "Debt Accounts", count: debtAccounts.count) }
                    )
                }
                
                // SECTION 5: ACCOUNT GROUPS
                if !store.accountGroups.isEmpty {
                    DisclosureGroup(
                        isExpanded: $isGroupsExpanded,
                        content: {
                            ForEach(store.accountGroups) { group in
                                NavigationLink(value: AccountsRoute.group(group.id)) {
                                    HStack {
                                        Image(systemName: "folder")
                                            .foregroundStyle(.secondary)
                                            .accessibilityHidden(true)
                                        Text(group.name)
                                            .fontWeight(.medium)
                                        Spacer()
                                        // Read from cache — O(1) dictionary lookup
                                        Text((store.groupBalances[group.id] ?? 0).formattedCurrency(symbol: currencySymbol))
                                            .font(.rowAmount)
                                    }
                                }
                                .swipeActions(edge: .leading) {
                                    Button { groupToEdit = group } label: { Label("Edit", systemImage: "pencil") }
                                        .tint(.accentColor)
                                }
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) { groupToDelete = group } label: { Label("Delete", systemImage: "trash") }
                                }
                            }
                        },
                        label: { headerLabel(title: "Groups", count: store.accountGroups.count) }
                    )
                }
                
                // SECTION 6: ARCHIVED
                if !archivedAccounts.isEmpty {
                    DisclosureGroup(
                        isExpanded: $isArchivedExpanded,
                        content: {
                            ForEach(archivedAccounts) { account in
                                NavigationLink(value: AccountsRoute.account(account.id)) {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(account.name)
                                                .font(.headline)
                                                .foregroundColor(.secondary)
                                            
                                            HStack(spacing: 4) {
                                                Image(systemName: "archivebox.fill")
                                                    .font(.caption)
                                                Text("Archived")
                                                    .font(.caption)
                                            }
                                            .foregroundColor(.secondary)
                                        }
                                        Spacer()
                                        // Read from cache — O(1) dictionary lookup
                                        Text((store.balances[account.id] ?? 0).formattedCurrency(symbol: currencySymbol))
                                            .font(.rowAmount)
                                            .foregroundColor(.secondary)
                                    }
                                }
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) { accountToDelete = account } label: { Label("Delete", systemImage: "trash") }
                                }
                            }
                        },
                        label: { headerLabel(title: "Archived", count: archivedAccounts.count) }
                    )
                }

            }
            // Reconcile and Add sit in a bar at the bottom, within reach of
            // a thumb; the list ends above it instead of under it.
            .safeAreaInset(edge: .bottom) {
                BottomActionBar {
                    Button { showingReconcileSheet = true } label: {
                        Label("Reconcile", systemImage: "checkmark.seal")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(store.accounts.isEmpty)

                    Menu {
                        Button { globalAddAccountTrigger = true } label: { Label("New Account", systemImage: "plus") }
                        Button { globalAddGroupTrigger = true } label: { Label("New Account Group", systemImage: "folder.badge.plus") }
                    } label: {
                        Label("New Account", systemImage: "plus")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        .navigationTitle("Accounts")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(action: toggleAllSections) {
                    let anyExpanded = isDebitExpanded || isGoalsExpanded || isLimitsExpanded || isDebtsExpanded || isGroupsExpanded
                    Label(anyExpanded ? "Collapse All" : "Expand All",
                          systemImage: anyExpanded ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left")
                }
            }
        }
        .confirmingDeletion(of: $groupToDelete) { group in
            "Delete “\(group.name)”?"
        } message: { _ in
            "Only the group is deleted. The accounts in it stay as they are."
        } delete: { group in
            if case .group(group.id) = selection { selection = nil }
            store.deleteAccountGroup(group)
        }
        .confirmingDeletion(of: $accountToDelete) { account in
            "Delete “\(account.name)”?"
        } message: { account in
            let count = transactionStore.transactions.filter { $0.accountID == account.id }.count
            return count == 0
                ? "This account has no transactions. This can't be undone."
                : "Its \(count) transaction\(count == 1 ? "" : "s") stay in your history but will show the account as Unknown. This can't be undone."
        } delete: { account in
            if case .account(account.id) = selection { selection = nil }
            store.deleteAccount(account)
        }
        .sheet(item: $accountToEdit) { account in
            EditAccountView(account: account)
        }
        .sheet(item: $groupToEdit) { group in
            AddAccountGroupView(groupToEdit: group)
        }
        .sheet(isPresented: $showingReconcileSheet) {
            NavigationStack {
                ReconcileSessionView()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close") { showingReconcileSheet = false }
                        }
                    }
            }
        }
    }
    
    private func toggleAllSections() {
        withMotion {
            let anyExpanded = isDebitExpanded || isGoalsExpanded || isLimitsExpanded || isDebtsExpanded || isGroupsExpanded
            let newState = !anyExpanded
            isDebitExpanded = newState
            isGoalsExpanded = newState
            isLimitsExpanded = newState
            isDebtsExpanded = newState
            isGroupsExpanded = newState
        }
    }

    private func headerLabel(title: String, count: Int) -> some View {
        HStack {
            Text(title).font(.headline).foregroundColor(.primary)
            Spacer()
            Text("\(count)")
                .font(.subheadline.monospacedDigit())
                .foregroundColor(.secondary)
                .accessibilityLabel("\(count) account\(count == 1 ? "" : "s")")
        }
    }
    
    @ViewBuilder
    private func accountRowLink(for account: Account) -> some View {
        NavigationLink(value: AccountsRoute.account(account.id)) {
            AccountRow(account: account)
        }
        .swipeActions(edge: .leading) {
            Button { accountToEdit = account } label: { Label("Edit", systemImage: "pencil") }
            .tint(.accentColor)
        }
        .swipeActions(edge: .trailing) {
            Button {
                withMotion {
                    store.archiveAccount(account)
                }
            } label: {
                Label("Archive", systemImage: "archivebox")
            }
            .tint(.gray)
        }
    }
}

/// What the Accounts detail column shows.
enum AccountsRoute: Hashable {
    case account(UUID)
    case group(UUID)
}

// MARK: - Account Row

/// One account in the list: its type tile, name and balance, then a line
/// with its type, progress or milestone, and how recently it was checked,
/// and a progress bar for Goals, Limits and Debts.
struct AccountRow: View {
    // Balances come from the cache, so there is no need to observe
    // TransactionStore directly.
    @EnvironmentObject var store: AccountStore
    @AppStorage("currencySymbol") private var currencySymbol: String = "$"
    let account: Account

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            AccountTypeIcon(type: account.accountType, size: 32)

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(account.name)
                        .font(.body)
                        .fontWeight(.medium)
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text(currentBalance.formattedCurrency(symbol: currencySymbol))
                        .font(.rowAmount)
                        .foregroundColor(account.balanceColor(currentBalance))
                        .lineLimit(1)
                        .layoutPriority(1)
                }

                detailLine
                    .font(.caption)
                    .lineLimit(1)

                if let progress = account.progress(balance: currentBalance) {
                    ProgressView(value: progress)
                        .tint(barColor)
                        .accessibilityHidden(true)
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Detail Line

    /// The milestone when there is one; otherwise the type with its
    /// progress. Either way followed by how recently it was checked.
    @ViewBuilder
    private var detailLine: some View {
        HStack(spacing: 4) {
            if let milestone {
                Image(systemName: milestone.symbol)
                    .accessibilityHidden(true)
                Text(milestone.label(currencySymbol: currencySymbol))
            } else {
                Text(progressText)
            }
            if let freshness = reconciliationFreshness {
                // Shape and words, not colour alone, say how recently the
                // balance was checked.
                Image(systemName: freshness.symbol)
                    .foregroundStyle(freshness.color)
                    .padding(.leading, 6)
                    .accessibilityHidden(true)
                Text(freshness.shortLabel)
                    .foregroundStyle(.secondary)
            }
        }
        .foregroundStyle(milestone?.color ?? .secondary)
    }

    /// "Debit", "Goal · 30% of $2,000.00", "Limit · 8% of $2,000.00 used",
    /// "Debt · 33% paid off".
    private var progressText: String {
        let type = account.accountType.rawValue
        guard let progress = account.progress(balance: currentBalance) else { return type }
        let percent = Int((progress * 100).rounded(.down))
        switch account.accountType {
        case .goal:
            return "\(type) · \(percent)% of \(account.targetAmount?.formattedCurrency(symbol: currencySymbol) ?? "")"
        case .limit:
            return "\(type) · \(percent)% of \(account.targetAmount?.formattedCurrency(symbol: currencySymbol) ?? "") used"
        case .debt:
            return "\(type) · \(percent)% paid off"
        case .debit:
            return type
        }
    }

    // MARK: - Computed Properties

    /// O(1) dictionary lookup from the pre-computed balance cache.
    private var currentBalance: Decimal {
        store.balances[account.id] ?? 0
    }

    private var milestone: AccountMilestone? {
        account.milestone(balance: currentBalance)
    }

    /// The type's colour, or red once a Limit is over.
    private var barColor: Color {
        if case .overLimit = milestone { return .problem }
        return account.accountType.color
    }

    /// Nothing until the account has been reconciled once.
    private var reconciliationFreshness: ReconciliationFreshness? {
        account.lastReconciledDate == nil ? nil : account.reconciliationFreshness()
    }
}
