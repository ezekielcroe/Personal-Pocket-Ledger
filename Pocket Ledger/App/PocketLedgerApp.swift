//
//  PocketLedgerApp.swift
//  Pocket Ledger
//

import SwiftUI
import UserNotifications

extension Notification.Name {
    static let openTransactionTemplate = Notification.Name("openTransactionTemplate")
}

@main
struct PocketLedgerApp: App {
    @StateObject private var accountStore = AccountStore()
    @StateObject private var transactionStore = TransactionStore()
    @StateObject private var cloudSync = CloudSyncController.shared
    
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    @AppStorage("isAppLockEnabled") private var isAppLockEnabled: Bool = false
    @AppStorage("selectedTheme") private var selectedTheme: Int = 0
    @AppStorage("hasSeenOnboarding") private var hasSeenOnboarding: Bool = false
    
    @Environment(\.scenePhase) private var scenePhase
    @State private var isLocked = false
    
    @State private var selectedTab: Int = 0
    @State private var showAddAccount = false
    @State private var showAddGroup = false
    @State private var showAddTransaction = false

    var body: some Scene {
        WindowGroup {
            ZStack {
                ContentView(
                    selectedTab: $selectedTab,
                    showAddAccount: $showAddAccount,
                    showAddGroup: $showAddGroup,
                    showAddTransaction: $showAddTransaction
                )
                .environmentObject(accountStore)
                .environmentObject(transactionStore)
                .environmentObject(cloudSync)
                .preferredColorScheme(selectedTheme == 0 ? nil : (selectedTheme == 1 ? .light : .dark))
                
                // Loading overlay — blocks interaction until book data is fully loaded.
                // Prevents the silent-drop bug where saves fail because activeBook is nil.
                if !accountStore.isLoaded {
                    ZStack {
                        Color(.systemBackground).ignoresSafeArea()
                        if let problem = accountStore.loadProblem {
                            ContentUnavailableView {
                                Label("Couldn't Open Your Books", systemImage: "lock.doc")
                            } description: {
                                Text(problem)
                            } actions: {
                                Button("Try Again") {
                                    Task { await loadAndStart() }
                                }
                                .buttonStyle(.borderedProminent)
                            }
                        } else {
                            VStack(spacing: 16) {
                                ProgressView()
                                    .scaleEffect(1.2)
                                Text("Loading...")
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .transition(.opacity)
                    .zIndex(2)
                }
                
                if isLocked {
                    LockView(isLocked: $isLocked)
                        .zIndex(3)
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.2), value: accountStore.isLoaded)
            // Wire the two stores together BEFORE loading any data.
            // This ensures the very first loadTransactions call triggers a balance recompute.
            .task {
                transactionStore.accountStore = accountStore
                accountStore.transactionStore = transactionStore
                cloudSync.attach(accountStore: accountStore, transactionStore: transactionStore)
                await loadAndStart()
            }
            .alert("Some Data Was Set Aside",
                   isPresented: Binding(get: { accountStore.dataNotice != nil },
                                        set: { if !$0 { accountStore.dataNotice = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(accountStore.dataNotice ?? "")
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .inactive || newPhase == .background {
                    if isAppLockEnabled { isLocked = true }
                    // Bypass the debounce and flush any pending writes immediately.
                    accountStore.saveImmediately()
                    transactionStore.saveImmediately()
                    cloudSync.flush()
                    if newPhase == .background {
                        Task { await AutomaticBackups.runIfDue(accountStore: accountStore, transactionStore: transactionStore) }
                    }
                } else if newPhase == .active {
                    cloudSync.syncNow()
                }
            }
            .onAppear {
                if isAppLockEnabled { isLocked = true }
                appDelegate.transactionStore = transactionStore
            }
            
            // Show the User Manual on first launch only.
            // HelpView sets hasSeenOnboarding = true when the user taps "Get Started".
            .fullScreenCover(isPresented: Binding(
            get: { !hasSeenOnboarding },
            set: { _ in }
            )) {
            HelpView(isOnboarding: true)
            }
        }
        .commands {
            CommandMenu("Pocket Ledger") {
                Button("Go to Accounts") { selectedTab = 0 }
                    .keyboardShortcut("1", modifiers: [.command])
                
                Button("Go to Groups") { selectedTab = 1 }
                    .keyboardShortcut("2", modifiers: [.command])
                
                Button("Go to Transactions") { selectedTab = 2 }
                    .keyboardShortcut("3", modifiers: [.command])
                
                Divider()
                
                Button("Add Account") { showAddAccount = true }
                    .keyboardShortcut("A", modifiers: [.command])
                
                Button("Add Group") { showAddGroup = true }
                    .keyboardShortcut("G", modifiers: [.command])
                
                Button("Add Transaction") { showAddTransaction = true }
                    .keyboardShortcut("T", modifiers: [.command])
            }
        }
    }
}

extension PocketLedgerApp {
    /// Loads the books, then starts the services that need them.
    @MainActor
    func loadAndStart() async {
        await accountStore.loadBookIndex(transactionStore: transactionStore)
        guard accountStore.loadProblem == nil else { return }
        await cloudSync.startIfEnabled()
        await AutomaticBackups.runIfDue(accountStore: accountStore, transactionStore: transactionStore)
    }
}

class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    
    weak var transactionStore: TransactionStore?
    private var pendingTemplateID: String?
    
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, error in
            if let error = error {
                print("Notification permission error: \(error.localizedDescription)")
            }
        }
        // iCloud sync is told about changes from other devices by push.
        if UserDefaults.standard.bool(forKey: "iCloudSyncEnabled") {
            application.registerForRemoteNotifications()
        }
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let userInfo = response.notification.request.content.userInfo
        let templateID = userInfo["templateID"] as? String ?? response.notification.request.identifier
        
        if let store = transactionStore, !store.templates.isEmpty {
            postNotification(templateID: templateID)
        } else {
            // Cold launch: templates aren't loaded yet, so keep the ID and retry.
            pendingTemplateID = templateID
            startPollingForPendingNotification()
        }
        
        completionHandler()
    }
    
    /// Retries every 0.5s, up to 10 times, until templates have loaded.
    private func startPollingForPendingNotification() {
        var attempts = 0
        let maxAttempts = 10
        
        func poll() {
            guard let templateID = pendingTemplateID else { return }
            attempts += 1
            
            if let store = transactionStore,
               store.templates.contains(where: { $0.id.uuidString == templateID }) {
                postNotification(templateID: templateID)
                pendingTemplateID = nil
            } else if attempts < maxAttempts {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    poll()
                }
            } else {
                print("Deep link: gave up waiting for template \(templateID) after \(maxAttempts) attempts")
                pendingTemplateID = nil
            }
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            poll()
        }
    }
    
    private func postNotification(templateID: String) {
        NotificationCenter.default.post(
            name: .openTransactionTemplate,
            object: nil,
            userInfo: ["id": templateID]
        )
    }
    
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}
