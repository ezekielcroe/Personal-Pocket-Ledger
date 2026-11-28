import SwiftUI

struct ContentView: View {
    @EnvironmentObject var accountStore: AccountStore
    @EnvironmentObject var transactionStore: TransactionStore
    @AppStorage("defaultTab") private var defaultTab: Int = 0
    
    // MARK: - Navigation State (owned by PocketLedgerApp so menu commands can drive it)
    @Binding var selectedTab: Int
    @Binding var showAddAccount: Bool
    @Binding var showAddGroup: Bool
    @Binding var showAddTransaction: Bool
    
    // Deep Link State (Internal)
    @State private var pendingTemplate: TransactionTemplate?
    @ObservedObject private var reminderRouter = ReminderRouter.shared
    
    var body: some View {
        TabView(selection: $selectedTab) {
            // Tab 1: Accounts
            AccountsListView(
                globalAddAccountTrigger: $showAddAccount,
                globalAddGroupTrigger: $showAddGroup
            )
            .tabItem { Label("Accounts", systemImage: "building.columns") }
            .tag(0)
            
            // Tab 2: Transactions
            TransactionListView(
                globalAddTransactionTrigger: $showAddTransaction
            )
            .tabItem { Label("Transact", systemImage: "arrow.left.arrow.right") }
            .tag(1)
            
            // Tab 3: Templates
            TemplatesView()
                .tabItem { Label("Templates", systemImage: "doc.on.doc.fill") }
                .tag(2)
            
            // Tab 4: Insights
            InsightsView()
                .tabItem { Label("Insights", systemImage: "chart.pie.fill") }
                .tag(3)
            
            // Tab 5: More
            SettingsView()
                .tabItem { Label("More", systemImage: "ellipsis.circle.fill") }
                .tag(4)
        }
        .onAppear {
            // Sync with default tab setting on launch
            // We only set this if we are at the default 0 state
            if selectedTab == 0 {
                selectedTab = defaultTab
            }
        }
        
        // MARK: - Notification Handling
        .onChange(of: reminderRouter.request) { openTappedReminder() }
        .onChange(of: accountStore.isLoaded) { openTappedReminder() }
        .onAppear { openTappedReminder() }
        
        .sheet(isPresented: $showAddAccount) {
            AddAccountView()
        }
        
        .sheet(isPresented: $showAddGroup) {
            AddAccountGroupView()
        }
                
        .sheet(item: $pendingTemplate) { template in
            AddTransactionView(initialType: template.type, template: template)
                .environmentObject(transactionStore)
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
