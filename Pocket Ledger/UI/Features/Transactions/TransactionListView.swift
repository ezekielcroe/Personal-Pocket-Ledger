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
    /// Starts with the list showing. The automatic default hides it in a
    /// regular-width portrait window (an unfolded iPhone Duo held upright),
    /// leaving only the empty detail pane.
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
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
            NavigationSplitView(columnVisibility: $columnVisibility) {
                mainContent
                    .navigationSplitViewColumnWidth(min: 340, ideal: 420, max: 520)
            } detail: {
                NavigationStack { detailColumn }
            }
            .navigationSplitViewStyle(.balanced)
        } else {
            NavigationStack { mainContent }
        }
    }

    @ViewBuilder
    private var detailColumn: some View {
        if let id = detailTransactionID,
           let transaction = transactionStore.transactions.first(where: { $0.id == id }) {
            // Edit, Duplicate and Delete live on the details screen itself.
            TransactionDetailView(transaction: transaction)
                .id(transaction.id)
        } else {
            ContentUnavailableView("No Transaction Selected", systemImage: "list.bullet.rectangle",
                                   description: Text("Choose a transaction from the list to see its details."))
        }
    }

    private var mainContent: some View {
            transactionList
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
                        Label("List Options", systemImage: "ellipsis.circle")
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 16) {
                        // Search toggle button
                        Button {
                            withMotion {
                                isSearchActive.toggle()
                                if isSearchActive {
                                    isSearchFocused = true
                                } else {
                                    searchText = ""
                                    isSearchFocused = false
                                }
                            }
                        } label: {
                            Label(isSearchActive ? "Close search" : "Search",
                                  systemImage: isSearchActive ? "xmark" : "magnifyingglass")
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
                } else if !isEditMode {
                    addTransactionBar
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
            // A newly recorded transaction is highlighted once the add form
            // has closed, then fades. With Reduce Motion it simply goes.
            .task(id: JustAddedKey(ids: transactionStore.justAddedIDs,
                                   isFormOpen: globalAddTransactionTrigger || transactionToDuplicate != nil)) {
                guard !transactionStore.justAddedIDs.isEmpty,
                      !globalAddTransactionTrigger, transactionToDuplicate == nil else { return }
                try? await Task.sleep(for: .seconds(1.5))
                guard !Task.isCancelled else { return }
                withMotion(Motion.exit) { transactionStore.justAddedIDs.removeAll() }
            }
            .task(id: isSearchActive) {
                // When closing search, ensure list resets immediately
                if !isSearchActive && searchText.isEmpty {
                    await updateSearchResults()
                }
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
                if detailTransactionID == transaction.id { detailTransactionID = nil }
                transactionStore.deleteTransaction(transaction)
            }
    }
    
    // MARK: - Search Bar
    
    private var searchBar: some View {
        VStack(spacing: 0) {
            Divider()
            
            HStack(spacing: 12) {
                SearchField(prompt: "Search who, place, tags, notes, amounts...",
                            text: $searchText, focus: $isSearchFocused)
                
                Button("Cancel") {
                    withMotion {
                        searchText = ""
                        isSearchActive = false
                        isSearchFocused = false
                    }
                }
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
        ContentUnavailableView {
            Label("No Transactions Yet", systemImage: "list.bullet.rectangle")
        } description: {
            Text("Record what comes in and goes out, and your balances and Insights stay true to your bank.")
        } actions: {
            Button("Add Transaction") { globalAddTransactionTrigger = true }
                .buttonStyle(.borderedProminent)
        }
    }
    
    @ViewBuilder
    private var noSearchResultsState: some View {
        ContentUnavailableView {
            Label("No Matches for “\(searchText)”", systemImage: "magnifyingglass")
        } description: {
            Text(showArchivedTransactions
                 ? "Search looks at Who, Place, Tags, Notes, categories, accounts and amounts."
                 : "Search looks at Who, Place, Tags, Notes, categories, accounts and amounts. Older transactions are archived and not searched.")
        } actions: {
            Button("Clear Search") { searchText = "" }
            if !showArchivedTransactions && hasArchivedTransactions {
                Button("Search Archived Too") { showArchivedTransactions = true }
            }
        }
    }
    
    @ViewBuilder
    private var archivedOnlyState: some View {
        ContentUnavailableView {
            Label("Nothing in the Last 3 Months", systemImage: "archivebox")
        } description: {
            Text("Older transactions are archived to keep this list quick.")
        } actions: {
            Button("Show Archived") { showArchivedTransactions = true }
            Button("Add Transaction") { globalAddTransactionTrigger = true }
                .buttonStyle(.borderedProminent)
        }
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
                    Text("\(netFlow >= 0 ? "+" : "−")\(abs(netFlow).formattedCurrency(symbol: currencySymbol))")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Net \(netFlow.formattedCurrency(symbol: currencySymbol))")
                }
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
            }
            .swipeActions(edge: .trailing) {
                Button(role: .destructive) {
                    transactionToDelete = transaction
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
        .listRowBackground(rowHighlight(for: transaction))
        .swipeActions(edge: .leading) {
            Button {
                transactionToDuplicate = transaction
            } label: {
                Label("Duplicate", systemImage: "plus.square.on.square")
            }
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                transactionToDelete = transaction
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }
    
    /// The selected row on a wide screen, or a row that was just recorded,
    /// gets a light accent wash; everything else uses the list's own colour.
    private func rowHighlight(for transaction: Transaction) -> Color? {
        if showsDetailColumn && detailTransactionID == transaction.id {
            return Color.accentColor.opacity(0.15)
        }
        if transactionStore.justAddedIDs.contains(transaction.id) {
            return Color.accentColor.opacity(0.12)
        }
        return nil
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
                    .foregroundStyle(.tint)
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
            withMotion {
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
                    Label("Delete \(selection.count)", systemImage: "trash")
                }
                .buttonStyle(.bordered)
                .tint(.problem)
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
            .background(Color(UIColor.systemBackground))
        }
    }
    
    // MARK: - Add Bar

    /// "Add transaction" in a bar at the bottom: within reach of a thumb,
    /// and the list ends above it instead of scrolling underneath.
    private var addTransactionBar: some View {
        BottomActionBar {
            Button { globalAddTransactionTrigger = true } label: {
                Label("Add Transaction", systemImage: "plus")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
        }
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
        
        withMotion {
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
        
        withMotion {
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

/// Restarts the highlight timer when new transactions arrive or the add
/// form opens or closes.
private struct JustAddedKey: Equatable {
    let ids: Set<UUID>
    let isFormOpen: Bool
}
