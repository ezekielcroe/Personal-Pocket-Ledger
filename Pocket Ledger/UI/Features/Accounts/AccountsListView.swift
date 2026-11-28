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
        NavigationSplitView {
            accountsList
                .navigationSplitViewColumnWidth(min: 320, ideal: 380, max: 480)
        } detail: {
            NavigationStack {
                detail
            }
        }
    }
    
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
        ZStack(alignment: .bottomTrailing) {
            List(selection: $selection) {
                if store.accounts.isEmpty && store.accountGroups.isEmpty {
                    Text("No accounts yet. Tap + to add one.")
                        .foregroundColor(.secondary)
                        .padding()
                }

                // SECTION 1: DEBIT
                if !debitAccounts.isEmpty {
                    DisclosureGroup(
                        isExpanded: $isDebitExpanded,
                        content: { ForEach(debitAccounts) { accountRowLink(for: $0) } },
                        label: { headerLabel(title: "Debit accounts", count: debitAccounts.count) }
                    )
                }

                // SECTION 2: GOALS
                if !goalAccounts.isEmpty {
                    DisclosureGroup(
                        isExpanded: $isGoalsExpanded,
                        content: { ForEach(goalAccounts) { accountRowLink(for: $0) } },
                        label: { headerLabel(title: "Goal accounts", count: goalAccounts.count) }
                    )
                }
                
                // SECTION 3: LIMITS
                if !limitAccounts.isEmpty {
                    DisclosureGroup(
                        isExpanded: $isLimitsExpanded,
                        content: { ForEach(limitAccounts) { accountRowLink(for: $0) } },
                        label: { headerLabel(title: "Limit accounts", count: limitAccounts.count) }
                    )
                }
                
                // SECTION 4: DEBTS
                if !debtAccounts.isEmpty {
                    DisclosureGroup(
                        isExpanded: $isDebtsExpanded,
                        content: { ForEach(debtAccounts) { accountRowLink(for: $0) } },
                        label: { headerLabel(title: "Debt accounts", count: debtAccounts.count) }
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
                                            .foregroundColor(.blue)
                                        Text(group.name)
                                            .fontWeight(.medium)
                                        Spacer()
                                        // Read from cache — O(1) dictionary lookup
                                        Text((store.groupBalances[group.id] ?? 0).formattedCurrency(symbol: currencySymbol))
                                            .font(.system(.body, design: .monospaced))
                                            .foregroundColor(.secondary)
                                    }
                                }
                                .swipeActions(edge: .leading) {
                                    Button { groupToEdit = group } label: { Label("Edit", systemImage: "pencil") }
                                        .tint(.blue)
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
                                                    .font(.caption2)
                                                Text("Archived")
                                                    .font(.caption)
                                            }
                                            .foregroundColor(.secondary)
                                        }
                                        Spacer()
                                        // Read from cache — O(1) dictionary lookup
                                        Text((store.balances[account.id] ?? 0).formattedCurrency(symbol: currencySymbol))
                                            .font(.system(.body, design: .monospaced))
                                            .foregroundColor(.secondary)
                                            .opacity(0.6)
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

                // Footer spacer
                Color.clear.frame(height: 80).listRowBackground(Color.clear)
            }
            
            // FABs: Reconcile beside the add menu
            HStack(spacing: 14) {
                Button { showingReconcileSheet = true } label: {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 48, height: 48)
                        .background(Circle().fill(Color.green))
                        .shadow(radius: 4)
                }
                
                Menu {
                    Button { globalAddAccountTrigger = true } label: { Label("New Account", systemImage: "plus") }
                    Button { globalAddGroupTrigger = true } label: { Label("New Account Group", systemImage: "folder.badge.plus") }
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 56))
                        .foregroundColor(.blue)
                        .shadow(radius: 4)
                }
            }
            .padding()
        }
        .navigationTitle("Accounts")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(action: toggleAllSections) {
                    let anyExpanded = isDebitExpanded || isGoalsExpanded || isLimitsExpanded || isDebtsExpanded || isGroupsExpanded
                    Image(systemName: anyExpanded ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left")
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
                .environmentObject(store)
        }
        .sheet(item: $groupToEdit) { group in
            AddAccountGroupView(groupToEdit: group)
                .environmentObject(store)
                .environmentObject(transactionStore)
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
            .environmentObject(store)
            .environmentObject(transactionStore)
        }
    }
    
    private func toggleAllSections() {
        withAnimation {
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
                .font(.caption).foregroundColor(.secondary)
                .padding(.horizontal, 8)
                .background(Color(.secondarySystemBackground))
                .clipShape(Capsule())
        }
    }
    
    @ViewBuilder
    private func accountRowLink(for account: Account) -> some View {
        NavigationLink(value: AccountsRoute.account(account.id)) {
            AccountRow(account: account)
        }
        .swipeActions(edge: .leading) {
            Button { accountToEdit = account } label: { Label("Edit", systemImage: "pencil") }
            .tint(.blue)
        }
        .swipeActions(edge: .trailing) {
            Button {
                withAnimation {
                    store.archiveAccount(account)
                }
            } label: {
                Label("Archive", systemImage: "archivebox")
            }
            .tint(.orange)
        }
    }
}

/// What the Accounts detail column shows.
enum AccountsRoute: Hashable {
    case account(UUID)
    case group(UUID)
}

// MARK: - Account Row

struct AccountRow: View {
    // AccountRow now only needs AccountStore — balances come from the cache,
    // so there is no need to observe TransactionStore directly.
    @EnvironmentObject var store: AccountStore
    @AppStorage("currencySymbol") private var currencySymbol: String = "$"
    let account: Account

    var body: some View {
        HStack(spacing: 8) {
            // 1. LEFT SIDE: Name & Type
            VStack(alignment: .leading, spacing: 3) {
                // Row A: Name + Badge + Reconciliation Dot
                HStack(spacing: 6) {
                    Text(account.name)
                        .font(.body)
                        .fontWeight(.medium)
                        .foregroundColor(.primary)
                    
                    if let badge = account.statusBadge(balance: currentBalance) {
                        AccountStatusBadgeView(badge: badge)
                            .scaleEffect(0.75)
                    }
                    
                    // Reconciliation Status Dot
                    if let dotColor = reconciliationColor {
                        Circle()
                            .fill(dotColor)
                            .frame(width: 8, height: 8)
                            .padding(.leading, 2)
                    }
                }
                
                // Row B: Icon + Label
                HStack(spacing: 4) {
                    Image(systemName: account.accountType.icon)
                        .foregroundColor(account.accountType.color)
                    
                    Text(accountTypeLabel)
                        .foregroundColor(.secondary)
                }
                .font(.caption)
            }
            
            Spacer()
            
            // 2. RIGHT SIDE: Balance
            balanceView
                .font(.system(.body, design: .monospaced))
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 6)
    }
    
    // MARK: - Reconciliation Logic
    private var reconciliationColor: Color? {
        guard let date = account.lastReconciledDate else { return nil }
        
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: date)
        let end = calendar.startOfDay(for: Date())
        let days = calendar.dateComponents([.day], from: start, to: end).day ?? 0
        
        if days < 7 { return .green }
        if days < 30 { return .yellow }
        return .red
    }
    
    // MARK: - Balance View
    
    @ViewBuilder
    private var balanceView: some View {
        switch account.accountType {
        case .debit:
            Text(currentBalance.formattedCurrency(symbol: currencySymbol))
                .foregroundColor(balanceColor)
                
        case .goal:
            if let target = account.targetAmount {
                let isMet = currentBalance >= target
                VStack(alignment: .trailing, spacing: 0) {
                    Text(currentBalance.formattedCurrency(symbol: currencySymbol))
                        .foregroundColor(isMet ? .green : .primary)
                    
                    Text("of \(target.formattedCurrency(symbol: currencySymbol))")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            } else {
                 Text(currentBalance.formattedCurrency(symbol: currencySymbol))
            }
            
        case .limit:
            if let target = account.targetAmount {
                let isOverLimit = currentBalance > target
                VStack(alignment: .trailing, spacing: 0) {
                    Text(currentBalance.formattedCurrency(symbol: currencySymbol))
                        .foregroundColor(isOverLimit ? .red : .primary)
                    
                    Text("/ \(target.formattedCurrency(symbol: currencySymbol))")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            } else {
                Text(currentBalance.formattedCurrency(symbol: currencySymbol))
            }
            
        case .debt:
            Text(currentBalance.formattedCurrency(symbol: currencySymbol))
                .foregroundColor(currentBalance > 0 ? .orange : .green)
        }
    }
    
    // MARK: - Computed Properties
    
    /// O(1) dictionary lookup from the pre-computed balance cache.
    private var currentBalance: Decimal {
        store.balances[account.id] ?? 0
    }
    
    private var accountTypeLabel: String {
        account.accountType.rawValue.capitalized
    }
    
    private var balanceColor: Color {
        switch account.accountType {
        case .debit:
            return currentBalance < 0 ? .red : .primary
        default:
            return .primary
        }
    }
}
