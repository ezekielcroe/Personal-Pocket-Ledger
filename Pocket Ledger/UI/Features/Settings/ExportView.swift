import SwiftUI
import UniformTypeIdentifiers

struct ExportView: View {
    @EnvironmentObject var accountStore: AccountStore
    @EnvironmentObject var transactionStore: TransactionStore

    enum Kind: String, CaseIterable, Identifiable {
        case csv = "Spreadsheet"
        case backup = "Backup"
        var id: String { rawValue }
    }

    enum Period: String, CaseIterable, Identifiable {
        case thisMonth = "This Month"
        case lastMonth = "Last Month"
        case lastThreeMonths = "Last 3 Months"
        case thisYear = "This Year"
        case lastYear = "Last Year"
        case allTime = "All Time"
        case custom = "Custom"
        var id: String { rawValue }
    }

    @State private var kind: Kind = .csv

    // Spreadsheet options
    @State private var period: Period = .thisMonth
    @State private var customStart = Calendar.current.date(byAdding: .month, value: -1, to: Date()) ?? Date()
    @State private var customEnd = Date()
    @State private var selectedAccountIDs: Set<UUID>? = nil
    @State private var includesTransfers = true
    @State private var includesAdjustments = true

    // Backup options
    @State private var backsUpAllBooks = true

    // Output
    @State private var fileToSave: ExportFile?
    @State private var shareItem: ShareItem?
    @State private var errorMessage: String?
    @State private var isPreparing = false
    @State private var showsMissing = false

    var body: some View {
        Form {
            Section {
                Picker("Export", selection: $kind) {
                    ForEach(Kind.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }

            switch kind {
            case .csv: csvSections
            case .backup: backupSections
            }

            Section {
                Button {
                    attemptExport(forSharing: false)
                } label: {
                    Label("Save to Files", systemImage: "folder")
                }
                Button {
                    attemptExport(forSharing: true)
                } label: {
                    Label("Share…", systemImage: "square.and.arrow.up")
                }
                if showsMissing && !canExport {
                    MissingFieldNote(text: "Choose at least one account to export")
                }
            }
            .disabled(isPreparing)

            if kind == .backup {
                Section {
                    NavigationLink {
                        BackupsView()
                    } label: {
                        Label("Automatic Backups", systemImage: "clock.arrow.circlepath")
                    }
                }
            }
        }
        .navigationTitle("Export Data")
        .navigationBarTitleDisplayMode(.inline)
        .fileExporter(isPresented: Binding(get: { fileToSave != nil }, set: { if !$0 { fileToSave = nil } }),
                      document: fileToSave,
                      contentType: fileToSave?.contentType ?? .json,
                      defaultFilename: fileToSave?.fileName) { result in
            if case .failure(let error) = result {
                errorMessage = error.localizedDescription
            }
            fileToSave = nil
        }
        .sheet(item: $shareItem) { item in
            ShareSheet(url: item.url)
                .presentationDetents([.medium, .large])
        }
        .alert("Couldn't Export", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("Copy Error Details") { UIPasteboard.general.string = errorMessage }
            Button("Close", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: - Spreadsheet

    @ViewBuilder
    private var csvSections: some View {
        Section("Period") {
            Picker("Period", selection: $period) {
                ForEach(Period.allCases) { Text($0.rawValue).tag($0) }
            }
            if period == .custom {
                DatePicker("From", selection: $customStart, displayedComponents: .date)
                DatePicker("To", selection: $customEnd, in: customStart..., displayedComponents: .date)
            }
        }

        Section {
            NavigationLink {
                AccountMultiPicker(accounts: accountStore.accounts, selection: $selectedAccountIDs)
            } label: {
                LabeledContent("Accounts", value: accountSummary)
            }
            Toggle("Transfers", isOn: $includesTransfers)
            Toggle("Reconciliation Adjustments", isOn: $includesAdjustments)
        } header: {
            Text("Include")
        } footer: {
            Text(csvFooter)
        }
    }

    private var csvOptions: CSVExportOptions {
        let (start, end) = dateRange
        return CSVExportOptions(startDate: start, endDate: end,
                                accountIDs: selectedAccountIDs,
                                includesTransfers: includesTransfers,
                                includesAdjustments: includesAdjustments)
    }

    private var exporter: CSVExporter {
        CSVExporter(accounts: accountStore.accounts, categories: transactionStore.categories)
    }

    private var selectedTransactionCount: Int {
        exporter.transactions(from: transactionStore.transactions, options: csvOptions).count
    }

    private var csvFooter: String {
        let count = selectedTransactionCount
        let rows = count == 1 ? "1 transaction" : "\(count) transactions"
        return "\(rows) from \(accountStore.activeBook?.name ?? "this book"). Opens in Numbers, Excel and Google Sheets."
    }

    private var accountSummary: String {
        guard let selected = selectedAccountIDs else { return "All" }
        return "\(selected.count) of \(accountStore.accounts.count)"
    }

    /// First and last day of the chosen period.
    private var dateRange: (Date, Date) {
        let calendar = Calendar.current
        let now = Date()
        func start(of component: Calendar.Component, offset: Int) -> Date {
            let base = calendar.dateInterval(of: component, for: now)?.start ?? now
            return calendar.date(byAdding: component, value: offset, to: base) ?? base
        }
        func dayBefore(_ date: Date) -> Date {
            calendar.date(byAdding: .day, value: -1, to: date) ?? date
        }

        switch period {
        case .thisMonth:       return (start(of: .month, offset: 0), now)
        case .lastMonth:       return (start(of: .month, offset: -1), dayBefore(start(of: .month, offset: 0)))
        case .lastThreeMonths: return (start(of: .month, offset: -2), now)
        case .thisYear:        return (start(of: .year, offset: 0), now)
        case .lastYear:        return (start(of: .year, offset: -1), dayBefore(start(of: .year, offset: 0)))
        case .allTime:
            let first = transactionStore.transactions.map(\.date).min() ?? now
            let last = transactionStore.transactions.map(\.date).max() ?? now
            return (first, max(last, now))
        case .custom:          return (customStart, max(customEnd, customStart))
        }
    }

    // MARK: - Backup

    @ViewBuilder
    private var backupSections: some View {
        Section {
            Picker("Books", selection: $backsUpAllBooks) {
                Text("All Books (\(accountStore.availableBooks.count))").tag(true)
                Text(accountStore.activeBook?.name ?? "This Book").tag(false)
            }
        } footer: {
            Text("A backup holds everything needed to restore: accounts, groups, transactions, categories, templates, buckets and saved filters.")
        }

        if !backsUpAllBooks {
            Section("This Book") {
                LabeledContent("Transactions", value: "\(transactionStore.transactions.count)")
                LabeledContent("Accounts", value: "\(accountStore.accounts.count)")
                LabeledContent("Templates", value: "\(transactionStore.templates.count)")
                LabeledContent("Categories", value: "\(transactionStore.categories.count)")
            }
        }
    }

    // MARK: - Producing the File

    private var canExport: Bool {
        kind == .backup || selectedAccountIDs?.isEmpty != true
    }

    /// Exports, or says what's missing when no account is chosen.
    private func attemptExport(forSharing: Bool) {
        guard canExport else {
            showsMissing = true
            Haptics.notify(.warning)
            return
        }
        Task { await prepare(forSharing: forSharing) }
    }

    private func prepare(forSharing: Bool) async {
        isPreparing = true
        defer { isPreparing = false }
        do {
            let file = try await makeFile()
            if forSharing {
                shareItem = ShareItem(url: try file.temporaryURL())
            } else {
                fileToSave = file
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func makeFile() async throws -> ExportFile {
        let stamp = CSVExporter.dateString(Date())
        switch kind {
        case .csv:
            let text = exporter.csv(from: transactionStore.transactions, options: csvOptions)
            let (start, end) = dateRange
            let name = "\(accountStore.activeBook?.name ?? "Pocket Ledger") \(CSVExporter.dateString(start)) to \(CSVExporter.dateString(end))"
            return ExportFile(data: Data(text.utf8), fileName: name, contentType: .commaSeparatedText)
        case .backup:
            let archive = try await accountStore.makeBackupArchive(transactionStore: transactionStore,
                                                                   allBooks: backsUpAllBooks)
            let scope = backsUpAllBooks ? "All Books" : (accountStore.activeBook?.name ?? "Book")
            return ExportFile(data: try BackupCoding.encode(archive),
                              fileName: "Pocket Ledger Backup \(scope) \(stamp)",
                              contentType: .json)
        }
    }
}

// MARK: - Account Filter

/// Picks which accounts a spreadsheet includes. `nil` means all of them,
/// so accounts added later are included too.
private struct AccountMultiPicker: View {
    let accounts: [Account]
    @Binding var selection: Set<UUID>?

    var body: some View {
        List {
            Section {
                Button {
                    selection = selection == nil ? [] : nil
                } label: {
                    row(title: "All Accounts", isOn: selection == nil)
                }
            }
            Section {
                ForEach(accounts) { account in
                    Button {
                        toggle(account.id)
                    } label: {
                        row(title: account.name,
                            subtitle: account.isArchived ? "Archived" : account.accountType.rawValue,
                            isOn: selection?.contains(account.id) ?? true)
                    }
                }
            }
        }
        .navigationTitle("Accounts")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func toggle(_ id: UUID) {
        var current = selection ?? Set(accounts.map(\.id))
        if current.contains(id) { current.remove(id) } else { current.insert(id) }
        selection = current.count == accounts.count ? nil : current
    }

    private func row(title: String, subtitle: String? = nil, isOn: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(.primary)
                if let subtitle {
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(isOn ? Color.accentColor : .secondary)
                .imageScale(.large)
        }
        .contentShape(Rectangle())
    }
}
