import SwiftUI
import UIKit

struct TransactionListView: View {
    @EnvironmentObject var transactionStore: TransactionStore
    @EnvironmentObject var accountStore: AccountStore
    @AppStorage("currencySymbol") private var currencySymbol: String = "$"
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    
    // Binding from ContentView for Shortcut support
    @Binding var globalAddTransactionTrigger: Bool
    
    // MARK: - State
    @State private var transactionToEdit: Transaction?
    @State private var transactionToDuplicate: Transaction?
    /// On a wide screen, the transaction shown beside the list.
    @State private var detailTransactionID: Transaction.ID?
    @State private var transactionToDelete: Transaction?
    
    // Multi-Selection State
    @State private var selection = Set<Transaction.ID>()
    @State private var isEditMode = false
    /// Selected transactions waiting for the user to confirm deletion.
    @State private var pendingBulkDelete: Set<Transaction.ID>?
    
    // MARK: - Temporal Grouping State
    /// The grouped, filtered list on screen; rebuilt off the main thread.
    @State private var displayedGroups: [TimeGroup] = []
    @State private var collapsedGroups: Set<TimeGroupID> = []
    
    // MARK: - Archive State
    @AppStorage("showArchivedTransactions") private var showArchivedTransactions: Bool = false
    
    // MARK: - Search State
    @State private var searchText: String = ""
    @State private var isSearchActive: Bool = false
    @FocusState private var isSearchFocused: Bool

    /// Wide screens (iPad, an unfolded iPhone Duo) show the tapped
    /// transaction beside the list; narrow ones open it for editing.
    private var showsDetailColumn: Bool { horizontalSizeClass == .regular }

    var body: some View {
        if showsDetailColumn {
            NavigationSplitView {
                mainContent
                    .navigationSplitViewColumnWidth(min: 340, ideal: 420, max: 520)
            } detail: {
                NavigationStack { detailColumn }
            }
        } else {
            NavigationStack { mainContent }
        }
    }

    @ViewBuilder
    private var detailColumn: some View {
        if let id = detailTransactionID,
           let transaction = transactionStore.transactions.first(where: { $0.id == id }) {
            TransactionDetailView(transaction: transaction)
                .toolbar {
                    ToolbarItemGroup(placement: .primaryAction) {
                        Button { transactionToDuplicate = transaction } label: {
                            Label("Duplicate", systemImage: "plus.square.on.square")
                        }
                        Button(role: .destructive) { transactionToDelete = transaction } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        Button("Edit") { transactionToEdit = transaction }
                    }
                }
        } else {
            ContentUnavailableView("No Transaction Selected", systemImage: "list.bullet.rectangle",
                                   description: Text("Choose a transaction from the list."))
        }
    }

    private var mainContent: some View {
            ZStack(alignment: .bottomTrailing) {
                // Main List
                transactionList
                
                // Floating Add Button (only when not in edit mode and not searching)
                if !isEditMode && !isSearchActive {
                    floatingAddButton
                }
            }
            .navigationTitle("Transactions")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Menu {
                        Button {
                            toggleAllGroups()
                        } label: {
                            let allCollapsed = collapsedGroups.count == displayedGroups.count
                            Label(allCollapsed ? "Expand All" : "Collapse All",
                                  systemImage: allCollapsed ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                        }
                        
                        Divider()
                        
                        Button {
                            showArchivedTransactions.toggle()
                        } label: {
                            Label(showArchivedTransactions ? "Hide Archived" : "Show Archived",
                                  systemImage: showArchivedTransactions ? "eye.slash" : "eye")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 16) {
                        // Search toggle button
                        Button {
                            withAnimation {
                                isSearchActive.toggle()
                                if isSearchActive {
                                    isSearchFocused = true
                                } else {
                                    searchText = ""
                                    isSearchFocused = false
                                }
                            }
                        } label: {
                            Image(systemName: isSearchActive ? "xmark" : "magnifyingglass")
                        }
                        
                        editButton
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if isEditMode && !selection.isEmpty {
                    multiSelectActionBar
                } else if isSearchActive {
                    searchBar
                }
            }
            // Sheets
            .sheet(isPresented: $globalAddTransactionTrigger) {
                AddTransactionView()
            }
            .sheet(item: $transactionToEdit) { transaction in
                AddTransactionView(editingTransaction: transaction)
            }
            .sheet(item: $transactionToDuplicate) { transaction in
                AddTransactionView(duplicatingTransaction: transaction)
            }
            // MARK: - ASYNC SEARCH TRIGGERS
            // Re-filter as the search text changes, after a short pause while typing.
            .task(id: searchText) {
                // Debounce: Wait 0.3s if user is typing, unless clearing search
                if !searchText.isEmpty {
                    try? await Task.sleep(nanoseconds: 300_000_000)
                }
                await updateSearchResults()
            }
            // Re-filter immediately when the transactions themselves change.
            .task(id: transactionStore.transactions) {
                await updateSearchResults()
            }
            .task(id: showArchivedTransactions) {
                await updateSearchResults()
            }
            .task(id: isSearchActive) {
                // When closing search, ensure list resets immediately
                if !isSearchActive && searchText.isEmpty {
                    await updateSearchResults()
                }
            }
            .confirmingDeletion(of: $transactionToDelete) { _ in
                "Delete Transaction?"
            } message: { transaction in
                transaction.linkedTransactionID == nil
                    ? "This can't be undone."
                    : "Both sides of this transfer are deleted. This can't be undone."
            } delete: { transaction in
                if detailTransactionID == transaction.id { detailTransactionID = nil }
                transactionStore.deleteTransaction(transaction)
            }
    }
    
    // MARK: - Search Bar
    
    private var searchBar: some View {
        VStack(spacing: 0) {
            Divider()
            
            HStack(spacing: 12) {
                SearchField(prompt: "Search remarks, categories, accounts, amounts...",
                            text: $searchText, focus: $isSearchFocused)
                
                Button("Cancel") {
                    withAnimation {
                        searchText = ""
                        isSearchActive = false
                        isSearchFocused = false
                    }
                }
                .foregroundColor(.blue)
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
            .background(Color(UIColor.systemBackground))
        }
    }
    
    // MARK: - Main List
    
    @ViewBuilder
    private var transactionList: some View {
        List(selection: $selection) {
            if transactionStore.transactions.isEmpty {
                emptyState
            } else if displayedGroups.isEmpty {
                if isSearchActive && !searchText.isEmpty {
                    noSearchResultsState
                } else if !showArchivedTransactions && visibleTransactionsCount == 0 {
                    archivedOnlyState
                } else {
                    // Fallback (usually implies loading or actual empty state)
                     emptyState
                }
            } else {
                ForEach(displayedGroups, id: \.id) { group in
                    temporalSection(for: group)
                }
                
                // Pagination: Load Archived Button
                if hasArchivedTransactions && !showArchivedTransactions && !isSearchActive {
                    loadArchivedSection
                }
            }
            
            // Spacer for FAB/action bar/search bar
            Color.clear.frame(height: 100).listRowBackground(Color.clear)
        }
        .environment(\.editMode, .constant(isEditMode ? .active : .inactive))
        .confirmingDeletion(of: $pendingBulkDelete) { ids in
            "Delete \(ids.count) Transaction\(ids.count == 1 ? "" : "s")?"
        } message: { _ in
            "Both sides of any transfer are deleted, and balances update. This can't be undone."
        } delete: { ids in
            deleteTransactions(ids)
        }
    }
    
    @ViewBuilder
    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "list.bullet.rectangle")
                .font(.system(size: 48))
                .foregroundColor(.secondary)
            Text("No transactions yet")
                .font(.headline)
            Text("Tap + to add your first transaction")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
    
    @ViewBuilder
    private var noSearchResultsState: some View {
        VStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 48))
                .foregroundColor(.secondary)
            Text("No results for \"\(searchText)\"")
                .font(.headline)
            Text("Try searching for remarks, categories, accounts, or amounts")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
    
    @ViewBuilder
    private var archivedOnlyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "archivebox")
                .font(.system(size: 48))
                .foregroundColor(.secondary)
            Text("All transactions are archived")
                .font(.headline)
            Text("Tap the menu to show archived transactions")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
    
    // MARK: - Temporal Section
    
    @ViewBuilder
    private func temporalSection(for group: TimeGroup) -> some View {
        let isCollapsed = collapsedGroups.contains(group.id)
        
        DisclosureGroup(
            isExpanded: Binding(
                get: { !isCollapsed },
                set: { isExpanded in
                    if isExpanded {
                        collapsedGroups.remove(group.id)
                    } else {
                        collapsedGroups.insert(group.id)
                    }
                }
            ),
            content: {
                ForEach(group.transactions) { transaction in
                    if isEditMode {
                        editModeRow(for: transaction)
                    } else {
                        normalModeRow(for: transaction)
                    }
                }
            },
            label: {
                sectionHeader(for: group)
            }
        )
    }
    
    @ViewBuilder
    private func sectionHeader(for group: TimeGroup) -> some View {
        HStack {
            HStack(spacing: 6) {
                if group.period == .archived {
                    Image(systemName: "archivebox.fill")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Text(group.displayName)
                    .font(.headline)
                    .foregroundColor(group.period == .archived ? .secondary : .primary)
            }
            
            Spacer()
            
            // Net flow + count
            HStack(spacing: 8) {
                // Net flow indicator
                let netFlow = group.netFlow
                if netFlow != 0 {
                    Text(netFlow >= 0 ? "+\(netFlow.formattedCurrency(symbol: currencySymbol))" : netFlow.formattedCurrency(symbol: currencySymbol))
                        .font(.caption)
                        .fontWeight(.medium)
                        .monospacedDigit()
                        .foregroundColor(netFlow >= 0 ? .green : .red)
                }
                
                // Transaction count
                Text("\(group.transactions.count)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Color(.secondarySystemBackground))
                    .clipShape(Capsule())
            }
        }
    }
    
    @ViewBuilder
    private func editModeRow(for transaction: Transaction) -> some View {
        TransactionRow(transaction: transaction)
            .tag(transaction.id)
            .swipeActions(edge: .leading) {
                Button {
                    transactionToDuplicate = transaction
                } label: {
                    Label("Duplicate", systemImage: "plus.square.on.square")
                }
                .tint(.orange)
            }
            .swipeActions(edge: .trailing) {
                Button(role: .destructive) {
                    transactionStore.deleteTransaction(transaction)
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
    }
    
    @ViewBuilder
    private func normalModeRow(for transaction: Transaction) -> some View {
        Button {
            if showsDetailColumn {
                detailTransactionID = transaction.id
            } else {
                transactionToEdit = transaction
            }
        } label: {
            HStack {
                TransactionRow(transaction: transaction)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(showsDetailColumn && detailTransactionID == transaction.id
                           ? Color.accentColor.opacity(0.15) : nil)
        .swipeActions(edge: .leading) {
            Button {
                transactionToDuplicate = transaction
            } label: {
                Label("Duplicate", systemImage: "plus.square.on.square")
            }
            .tint(.orange)
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                transactionStore.deleteTransaction(transaction)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }
    
    // MARK: - Load Archived Section
    
    @ViewBuilder
    private var loadArchivedSection: some View {
        Section {
            Button {
                showArchivedTransactions = true
            } label: {
                HStack {
                    Spacer()
                    VStack(spacing: 4) {
                        Image(systemName: "archivebox")
                            .font(.title3)
                        Text("Show Archived Transactions")
                            .font(.subheadline)
                    }
                    .foregroundColor(.blue)
                    Spacer()
                }
                .padding(.vertical, 8)
            }
            .buttonStyle(.plain)
        }
    }
    
    // MARK: - Toolbar Buttons
    
    private var editButton: some View {
        Button(isEditMode ? "Done" : "Edit") {
            withAnimation {
                isEditMode.toggle()
                if !isEditMode {
                    selection.removeAll()
                }
            }
        }
    }
    
    // MARK: - Multi-Select Action Bar
    
    private var multiSelectActionBar: some View {
        VStack(spacing: 0) {
            Divider()
            
            HStack(spacing: 20) {
                // Selection count
                Text("\(selection.count) selected")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                
                Spacer()
                
                // Delete button
                Button(role: .destructive) {
                    pendingBulkDelete = selection
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "trash")
                            .font(.title3)
                        Text("Delete")
                            .font(.caption2)
                    }
                }
                .foregroundColor(.red)
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
            .background(Color(UIColor.systemBackground))
        }
    }
    
    // MARK: - Floating Add Button
    
    private var floatingAddButton: some View {
        FloatingAddButton(accessibilityLabel: "Add Transaction") {
            globalAddTransactionTrigger = true
        }
        .padding()
        .padding(.bottom, 10)
    }
    
    // MARK: - Async Search & Grouping Logic
    
    /// Filters and groups the transactions off the main thread.
    private func updateSearchResults() async {
        let transactions = transactionStore.transactions
        let categories = transactionStore.categories
        let accounts = accountStore.accounts
        let query = isSearchActive ? searchText : ""
        let showsArchived = showArchivedTransactions
        
        let newGroups = await Task.detached(priority: .userInitiated) {
            TransactionGrouper.groups(for: transactions, categories: categories, accounts: accounts,
                                      searchText: query, showsArchived: showsArchived)
        }.value
        
        // A newer search (or data change) has started; don't overwrite its result.
        guard !Task.isCancelled else { return }
        
        withAnimation {
            self.displayedGroups = newGroups
        }
    }
    
    // MARK: - Temporal Grouping Helpers
    
    private var archiveCutoffDate: Date {
        Self.archiveCutoff(now: Date())
    }
    
    /// Transactions before this are "Archived": anything older than the
    /// three calendar months the list shows (this month and the two before).
    /// It has to match those month sections exactly, or transactions between
    /// the two boundaries belong to neither and vanish from the list.
    static func archiveCutoff(now: Date, calendar: Calendar = .current) -> Date {
        TransactionGrouper.archiveCutoff(now: now, calendar: calendar)
    }
    
    private var hasArchivedTransactions: Bool {
        transactionStore.transactions.contains { $0.date < archiveCutoffDate }
    }
    
    /// Helper for Empty State Logic
    private var visibleTransactionsCount: Int {
        let cutoffDate = archiveCutoffDate
        return transactionStore.transactions.filter { $0.date >= cutoffDate }.count
    }
    
    // MARK: - Actions
    
    private func toggleAllGroups() {
        let allGroupIDs = Set(displayedGroups.map { $0.id })
        let allCollapsed = collapsedGroups.count == allGroupIDs.count
        
        withAnimation {
            if allCollapsed {
                collapsedGroups.removeAll()
            } else {
                collapsedGroups = allGroupIDs
            }
        }
    }

    private func deleteTransactions(_ ids: Set<Transaction.ID>) {
        // The store also removes linked transfer legs and refreshes balances.
        transactionStore.deleteTransactions(withIDs: ids)
        selection.removeAll()
        isEditMode = false
    }

}

// MARK: - Supporting Types

extension TransactionListView {
    typealias TimePeriod = TransactionGrouper.Period
    typealias TimeGroup = TransactionGrouper.Group
    typealias TimeGroupID = TransactionGrouper.GroupID
}
