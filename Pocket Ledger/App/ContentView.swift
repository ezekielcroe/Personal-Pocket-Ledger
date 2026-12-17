import SwiftUI

struct ContentView: View {
    @EnvironmentObject var accountStore: AccountStore
    @EnvironmentObject var transactionStore: TransactionStore
    @AppStorage("defaultTab") private var defaultTab: Int = 0
    
    // MARK: - Navigation State (owned by PocketLedgerApp so menu commands can drive it)
    @Binding var selectedTab: Int
    @Binding var showAddAccount: Bool
    @Binding var showAddGroup: Bool
    
    // Deep Link State (Internal)
    @State private var pendingTemplate: TransactionTemplate?
    @ObservedObject private var reminderRouter = ReminderRouter.shared
    @State private var hasAppliedDefaultTab = false
    
    var body: some View {
        TabView(selection: $selectedTab) {
            // Tab 1: Accounts
            AccountsListView(
                globalAddAccountTrigger: $showAddAccount,
                globalAddGroupTrigger: $showAddGroup
            )
            .stacksWhenNarrow()
            .tabItem { Label("Accounts", systemImage: "building.columns") }
            .tag(0)
            
            // Tab 2: Transactions
            TransactionListView(onAdd: { selectedTab = 2 })
            .stacksWhenNarrow()
            .tabItem { Label("Transact", systemImage: "arrow.left.arrow.right") }
            .tag(1)
            
            // Tab 3: Add — every new transaction starts here, from an
            // account (and optionally one of its templates).
            AddTab(showAddAccount: $showAddAccount)
                .tabItem { Label("Add", systemImage: "plus.circle.fill") }
                .tag(2)
            
            // Tab 4: Insights
            InsightsView()
                .tabItem { Label("Insights", systemImage: "chart.pie.fill") }
                .tag(3)
            
            // Tab 5: More
            SettingsView()
                .stacksWhenNarrow()
                .tabItem { Label("More", systemImage: "ellipsis.circle.fill") }
                .tag(4)
        }
        .onAppear {
            // Open the chosen default tab once per launch. onAppear also runs
            // when the view reappears (after a full-screen cover, for
            // example), which used to bounce people back to the default tab.
            if !hasAppliedDefaultTab {
                hasAppliedDefaultTab = true
                selectedTab = defaultTab
            }
            openTappedReminder()
        }
        
        // MARK: - Notification Handling
        .onChange(of: reminderRouter.request) { openTappedReminder() }
        .onChange(of: accountStore.isLoaded) { openTappedReminder() }
        
        .sheet(isPresented: $showAddAccount) {
            AddAccountView()
        }
        
        .sheet(isPresented: $showAddGroup) {
            AddAccountGroupView()
        }
                
        .sheet(item: $pendingTemplate) { template in
            AddTransactionView(initialType: template.type, template: template)
        }
    }
    
    /// Opens the Add Transaction form for a tapped reminder, switching to
    /// the reminder's book first if another one is open.
    private func openTappedReminder() {
        guard let request = reminderRouter.request, accountStore.isLoaded else { return }
        reminderRouter.request = nil
        Task {
            if let bookID = request.bookID, bookID != accountStore.activeBook?.id,
               let book = accountStore.availableBooks.first(where: { $0.id == bookID }) {
                await accountStore.switchToBook(book, transactionStore: transactionStore)
            }
            pendingTemplate = transactionStore.templates.first { $0.id == request.templateID }
        }
    }
}
