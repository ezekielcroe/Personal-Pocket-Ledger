import SwiftUI
import LocalAuthentication
import UniformTypeIdentifiers
import UIKit

struct SettingsView: View {
    @EnvironmentObject var accountStore: AccountStore
    @EnvironmentObject var transactionStore: TransactionStore
    @EnvironmentObject var cloudSync: CloudSyncController

    @State private var showingResetAlert = false
    @State private var showingImportPicker = false
    @State private var importError: String?
    @State private var showingImportAlert = false
    @State private var backupToRestore: IdentifiedContents?
    /// The page open in the detail column (see SettingsPage).
    @State private var selectedPage: SettingsPage?
    /// Starts with the list showing. The automatic default hides it in a
    /// regular-width portrait window (an unfolded iPhone Duo held upright),
    /// leaving only the empty detail pane.
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    // MARK: - Persistent Settings
    @AppStorage("currencySymbol") private var currencySymbol: String = "$"
    @AppStorage("selectedTheme") private var selectedTheme: Int = 0
    @AppStorage("isAppLockEnabled") private var isAppLockEnabled: Bool = false
    @AppStorage("hapticsEnabled") private var hapticsEnabled: Bool = true
    @AppStorage("fiscalStartDay") private var fiscalStartDay: Int = 1
    @AppStorage("defaultTab") private var defaultTab: Int = 0
    
    let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"

    var body: some View {
        // On a wide screen the list stays on the left and each page opens
        // beside it; on a narrow one this collapses to a normal push.
        NavigationSplitView(columnVisibility: $columnVisibility) {
            List(selection: $selectedPage) {
                // MARK: - 1. Books & Organization
                Section(header: Text("Management")) {
                    NavigationLink(value: SettingsPage.books) {
                        HStack {
                            Label("My Books", systemImage: "books.vertical")
                            Spacer()
                            Text(accountStore.activeBook?.name ?? "")
                                .foregroundColor(.secondary)
                        }
                    }
                    NavigationLink(value: SettingsPage.categories) {
                        Label("Categories", systemImage: "folder")
                    }
                    NavigationLink(value: SettingsPage.templates) {
                        Label("Templates", systemImage: "doc.on.doc")
                    }
                    NavigationLink(value: SettingsPage.transactionDetails) {
                        Label("Transaction Details", systemImage: "list.bullet.rectangle")
                    }
                    NavigationLink(value: SettingsPage.buckets) {
                        Label("Buckets", systemImage: "text.magnifyingglass")
                    }
                }

                // MARK: - 2. Regional & Temporal
                Section(header: Text("Regional & Fiscal")) {
                    HStack {
                        Label("Currency", systemImage: "banknote")
                        Spacer()
                        TextField("$", text: $currencySymbol)
                            .accessibilityLabel("Currency symbol")
                            .multilineTextAlignment(.trailing)
                            .frame(width: 50)
                            .textFieldStyle(.roundedBorder)
                    }
                    
                    Picker(selection: $fiscalStartDay, label: Label("Fiscal Start Day", systemImage: "calendar.badge.clock")) {
                        ForEach(1...28, id: \.self) { day in
                            Text("Day \(day)").tag(day)
                        }
                    }
                }
                
                // MARK: - 3. Experience
                                Section(header: Text("Experience")) {
                                    Picker(selection: $defaultTab, label: Label("Default Tab", systemImage: "square.grid.2x2")) {
                                        Text("Accounts").tag(0)
                                        Text("Transact").tag(1)
                                        Text("Add").tag(2)
                                        Text("Insights").tag(3)
                                        Text("More").tag(4)
                                    }
                                    
                                    Picker(selection: $selectedTheme, label: Label("Theme", systemImage: "paintpalette")) {
                                        Text("System").tag(0)
                                        Text("Light").tag(1)
                                        Text("Dark").tag(2)
                                    }
                                    
                                    Toggle(isOn: $hapticsEnabled) {
                                        Label("Haptic Feedback", systemImage: "hand.tap")
                                    }
                                }
                
                // MARK: - 4. Privacy
                Section(header: Text("Privacy")) {
                    Toggle(isOn: $isAppLockEnabled) {
                        Label("Require FaceID", systemImage: "faceid")
                    }
                    .onChange(of: isAppLockEnabled) { _, enabled in
                        if enabled { requestBiometricPermission() }
                    }
                }
                
                // MARK: - 5. Data
                Section(header: Text("Data")) {
                    NavigationLink(value: SettingsPage.iCloudSync) {
                        LabeledContent {
                            Text(cloudSync.isEnabled ? "On" : "Off")
                        } label: {
                            Label("iCloud Sync", systemImage: "icloud")
                        }
                    }
                    
                    NavigationLink(value: SettingsPage.export) {
                        Label("Export Data", systemImage: "square.and.arrow.up")
                    }
                    
                    NavigationLink(value: SettingsPage.backups) {
                        Label("Backups", systemImage: "clock.arrow.circlepath")
                    }
                    
                    Button {
                        showingImportPicker = true
                    } label: {
                        Label("Restore from File…", systemImage: "square.and.arrow.down")
                    }
                    
                    Button(role: .destructive) {
                        showingResetAlert = true
                    } label: {
                        Label("Erase Current Book", systemImage: "trash")
                    }
                }
                
                // MARK: - 6. About
                Section(header: Text("About")) {
                    NavigationLink(value: SettingsPage.userGuide) {
                        Label("User Guide", systemImage: "questionmark.circle")
                    }
                    
                    HStack {
                        Text("Version")
                        Spacer()
                        Text(appVersion).foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("More")
            
            // ALERT: Reset
            .alert("Erase “\(accountStore.activeBook?.name ?? "This Book")”?", isPresented: $showingResetAlert) {
                Button("Back Up First") { selectedPage = .backups }
                Button("Erase Everything", role: .destructive) {
                    triggerHaptic(.error)
                    accountStore.resetActiveBook(transactionStore: transactionStore)
                }
                Button("Cancel", role: .cancel) { }
            } message: {
                Text(eraseMessage)
            }
            
            // FILE PICKER: Import
            .fileImporter(
                isPresented: $showingImportPicker,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                handleImport(result)
            }
            
            .sheet(item: $backupToRestore) { item in
                RestoreBackupView(contents: item.contents) {
                    triggerHaptic(.success)
                }
            }
            
            // ALERT: Import Errors
            .alert("Couldn't Open the Backup", isPresented: $showingImportAlert) {
                Button("Copy Error Details") { UIPasteboard.general.string = importError }
                Button("Close", role: .cancel) { }
            } message: {
                Text(importError ?? "Unknown error")
            }
        } detail: {
            if let selectedPage {
                if selectedPage == .userGuide {
                    HelpView() // Brings its own navigation stack.
                } else {
                    NavigationStack {
                        page(selectedPage)
                    }
                    .id(selectedPage)
                }
            } else {
                ContentUnavailableView("Settings", systemImage: "gearshape",
                                       description: Text("Choose a setting from the list."))
            }
        }
        .navigationSplitViewStyle(.balanced)
    }
    
    @ViewBuilder
    private func page(_ page: SettingsPage) -> some View {
        switch page {
        case .books:      ManageBooksView()
        case .categories: ManageCategoriesView()
        case .buckets:    ManageBucketsView()
        case .templates:  ManageTemplatesView()
        case .transactionDetails: TransactionDetailsSettingsView()
        case .iCloudSync: CloudSyncSettingsView()
        case .export:     ExportView()
        case .backups:    BackupsView()
        case .userGuide:  HelpView()
        }
    }
    
    // MARK: - Private Helpers

    private var eraseMessage: String {
        var text = "Every account, group, transaction and template in this book is deleted, along with its reminders, saved views and buckets. Categories go back to the defaults. This can't be undone."
        if cloudSync.isEnabled {
            text += " With iCloud Sync on, the book is erased on your other devices too."
        }
        return text
    }
  
    private func triggerHaptic(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        Haptics.notify(type)
    }

    /// Reads the picked backup file, then shows the restore options.
    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            Task {
                do {
                    let data = try await StorageService.shared.readSecureData(from: url)
                    backupToRestore = IdentifiedContents(contents: try BackupCoding.decode(data))
                } catch {
                    importError = "This file isn't a Pocket Ledger backup, or it's damaged."
                    showingImportAlert = true
                    triggerHaptic(.error)
                }
            }
        case .failure(let error):
            importError = error.localizedDescription
            showingImportAlert = true
            triggerHaptic(.error)
        }
    }

    /// Requests FaceID/TouchID permissions for the app lock feature.
    private func requestBiometricPermission() {
        let context = LAContext()
        var error: NSError?
        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) {
            context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Lock Pocket Ledger") { success, _ in
                DispatchQueue.main.async {
                    if !success { isAppLockEnabled = false }
                }
            }
        } else {
            isAppLockEnabled = false
        }
    }
}

/// Pages reachable from the More tab.
enum SettingsPage: Hashable {
    case books, categories, templates, transactionDetails, buckets, iCloudSync, export, backups, userGuide
}
