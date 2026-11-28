import SwiftUI
import UniformTypeIdentifiers

/// Automatic backup settings, plus the list of backups already made, each of
/// which can be restored or shared.
struct BackupsView: View {
    @EnvironmentObject var accountStore: AccountStore
    @EnvironmentObject var transactionStore: TransactionStore

    @AppStorage(BackupSettings.frequencyKey) private var frequency: String = BackupFrequency.off.rawValue
    @AppStorage(BackupSettings.locationKey) private var location: String = BackupLocation.device.rawValue
    @AppStorage(BackupSettings.keepCountKey) private var keepCount: Int = BackupSettings.defaultKeepCount
    @AppStorage(BackupSettings.lastBackupKey) private var lastBackup: Double = 0

    @State private var backups: [BackupFile] = []
    @State private var isICloudDriveAvailable = false
    @State private var isWorking = false
    @State private var errorMessage: String?
    @State private var restoreItem: IdentifiedContents?
    @State private var shareItem: ShareItem?
    @State private var backupToDelete: BackupFile?

    private var selectedLocation: BackupLocation {
        BackupLocation(rawValue: location) ?? .device
    }

    var body: some View {
        Form {
            Section {
                Picker("Back Up", selection: $frequency) {
                    ForEach(BackupFrequency.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Picker("Save To", selection: $location) {
                    ForEach(BackupLocation.allCases) { place in
                        Text(place.title).tag(place.rawValue)
                            .disabled(place == .iCloudDrive && !isICloudDriveAvailable)
                    }
                }
                Picker("Keep", selection: $keepCount) {
                    ForEach([5, 10, 30, 90], id: \.self) { Text("Last \($0)").tag($0) }
                }
            } footer: {
                Text(settingsFooter)
            }

            Section {
                Button {
                    Task { await backUpNow() }
                } label: {
                    HStack {
                        Label("Back Up Now", systemImage: "arrow.clockwise.icloud")
                        if isWorking {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(isWorking)
            } footer: {
                if lastBackup > 0 {
                    Text("Last backup \(Date(timeIntervalSinceReferenceDate: lastBackup).formatted(.relative(presentation: .named))).")
                }
            }

            Section(selectedLocation.title) {
                if backups.isEmpty {
                    Text("No backups here yet.")
                        .foregroundStyle(.secondary)
                }
                ForEach(backups) { backup in
                    Menu {
                        Button {
                            Task { await open(backup) }
                        } label: {
                            Label("Restore…", systemImage: "arrow.uturn.backward")
                        }
                        Button {
                            Task { await share(backup) }
                        } label: {
                            Label("Share…", systemImage: "square.and.arrow.up")
                        }
                        Button(role: .destructive) {
                            backupToDelete = backup
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    } label: {
                        backupRow(backup)
                    }
                }
            }
        }
        .navigationTitle("Backups")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: location) { await reload() }
        .refreshable { await reload() }
        .sheet(item: $restoreItem) { item in
            RestoreBackupView(contents: item.contents)
        }
        .sheet(item: $shareItem) { item in
            ShareSheet(url: item.url)
                .presentationDetents([.medium, .large])
        }
        .confirmationDialog("Delete Backup?", isPresented: Binding(get: { backupToDelete != nil }, set: { if !$0 { backupToDelete = nil } }), titleVisibility: .visible) {
            Button("Delete Backup", role: .destructive) {
                if let backup = backupToDelete { Task { await delete(backup) } }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This backup will be permanently deleted.")
        }
        .alert("Backup Didn't Finish", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("Copy Error Details") { UIPasteboard.general.string = errorMessage }
            Button("Close", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var settingsFooter: String {
        switch selectedLocation {
        case .device:
            return "Backups include every book and stay encrypted on this device. They're lost if the app is deleted, so share one somewhere safe now and then."
        case .iCloudDrive:
            return "Backups include every book and appear in the Files app under iCloud Drive › Pocket Ledger. Files there are protected by your iCloud account but aren't end-to-end encrypted unless Advanced Data Protection is on."
        }
    }

    private func backupRow(_ backup: BackupFile) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(backup.date.formatted(date: .abbreviated, time: .shortened))
                    .foregroundStyle(.primary)
                Text(backup.isDownloaded
                     ? ByteCountFormatter.string(fromByteCount: backup.size, countStyle: .file)
                     : "In iCloud, downloads when opened")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "ellipsis.circle")
                .foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
    }

    // MARK: - Actions

    private func reload() async {
        isICloudDriveAvailable = await BackupService.shared.isAvailable(.iCloudDrive)
        if selectedLocation == .iCloudDrive && !isICloudDriveAvailable {
            errorMessage = BackupService.BackupError.locationUnavailable.errorDescription
            location = BackupLocation.device.rawValue
        }
        backups = await BackupService.shared.listBackups(in: selectedLocation)
    }

    private func backUpNow() async {
        isWorking = true
        defer { isWorking = false }
        if let message = await AutomaticBackups.backUpNow(accountStore: accountStore, transactionStore: transactionStore) {
            errorMessage = message
        }
        await reload()
    }

    private func open(_ backup: BackupFile) async {
        do {
            let data = try await BackupService.shared.read(backup)
            restoreItem = IdentifiedContents(contents: try BackupCoding.decode(data))
        } catch {
            errorMessage = "This backup couldn't be read. It may still be downloading from iCloud."
        }
    }

    private func share(_ backup: BackupFile) async {
        do {
            let data = try await BackupService.shared.read(backup)
            let name = backup.url.deletingPathExtension().lastPathComponent
            shareItem = ShareItem(url: try ExportFile(data: data, fileName: name, contentType: .json).temporaryURL())
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func delete(_ backup: BackupFile) async {
        do {
            try await BackupService.shared.delete(backup)
        } catch {
            errorMessage = error.localizedDescription
        }
        await reload()
    }
}

/// Lets backup contents drive `.sheet(item:)`.
struct IdentifiedContents: Identifiable {
    let id = UUID()
    let contents: BackupContents
}
