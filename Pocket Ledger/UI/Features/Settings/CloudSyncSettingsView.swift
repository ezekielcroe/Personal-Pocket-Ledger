import SwiftUI

struct CloudSyncSettingsView: View {
    @EnvironmentObject var cloudSync: CloudSyncController

    @State private var isSwitching = false
    @State private var isConfirmingDelete = false
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(get: { cloudSync.isEnabled }, set: { setEnabled($0) })) {
                    Label("Sync with iCloud", systemImage: "icloud")
                }
                .disabled(isSwitching)
            } footer: {
                Text("Keeps every book up to date on your iPhone and iPad. Book contents are stored in encrypted fields only your devices can read. Pocket Ledger keeps working offline and catches up when you're back online.")
            }

            if cloudSync.isEnabled {
                Section {
                    LabeledContent("Status") { statusView }
                    if let date = cloudSync.lastSyncDate {
                        LabeledContent("Last Synced") {
                            Text(date, format: .relative(presentation: .named))
                        }
                    }
                    Button("Sync Now") { cloudSync.syncNow() }
                        .disabled(cloudSync.status == .syncing || cloudSync.status == .starting)
                }

                Section {
                    Button("Delete Data from iCloud…", role: .destructive) {
                        isConfirmingDelete = true
                    }
                } footer: {
                    Text("Turning sync off keeps your books on this device and in iCloud. To remove them from iCloud, delete them here; books on this device stay.")
                }
            } else if case .unavailable(let message) = cloudSync.status {
                Section {
                    Label(message, systemImage: "exclamationmark.icloud")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("iCloud Sync")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Delete Data from iCloud?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete from iCloud", role: .destructive) { deleteCloudData() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Every Pocket Ledger book stored in iCloud will be deleted, and sync turns off. Other devices keep their own copies. Books on this device aren't affected.")
        }
        .alert("iCloud Sync Stopped", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("Copy Error Details") { UIPasteboard.general.string = errorMessage }
            Button("Close", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    @ViewBuilder
    private var statusView: some View {
        switch cloudSync.status {
        case .off:
            Text("Off")
        case .starting:
            HStack(spacing: 6) { ProgressView(); Text("Setting Up…") }
        case .syncing:
            HStack(spacing: 6) { ProgressView(); Text("Syncing") }
        case .upToDate:
            Label("Up to Date", systemImage: "checkmark.icloud")
                .foregroundStyle(Color.confirmed)
        case .unavailable(let message), .failed(let message):
            Label {
                Text(message).multilineTextAlignment(.trailing)
            } icon: {
                Image(systemName: "exclamationmark.icloud").foregroundStyle(Color.caution)
            }
            .foregroundStyle(.secondary)
        }
    }

    private func setEnabled(_ enabled: Bool) {
        isSwitching = true
        Task {
            defer { isSwitching = false }
            if enabled {
                errorMessage = await cloudSync.enable()
            } else {
                await cloudSync.disable()
            }
        }
    }

    private func deleteCloudData() {
        isSwitching = true
        Task {
            defer { isSwitching = false }
            do {
                try await cloudSync.deleteCloudData()
            } catch {
                errorMessage = "Couldn't delete your iCloud data: \(error.localizedDescription)"
            }
        }
    }
}
