import SwiftUI

/// Shown after picking a backup file. Lets the user choose, per book in the
/// file, whether to add it as a new book, replace a book on this device, or
/// skip it. Replacing asks for confirmation first.
struct RestoreBackupView: View {
    @EnvironmentObject var accountStore: AccountStore
    @EnvironmentObject var transactionStore: TransactionStore
    @Environment(\.dismiss) private var dismiss

    let contents: BackupContents
    var onRestored: () -> Void = {}

    @State private var destinations: [UUID: RestoreDestination] = [:]
    @State private var isConfirmingReplace = false
    @State private var isRestoring = false
    @State private var showsMissing = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                if showsMissing && chosen.isEmpty {
                    MissingFieldNote(text: "Choose at least one book to restore")
                }
                Section {
                    ForEach(contents.books) { archived in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(archived.book.name).font(.headline)
                            Text(summary(of: archived))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Picker("Restore as", selection: binding(for: archived)) {
                                Text("New Book").tag(RestoreDestination.newBook)
                                ForEach(accountStore.availableBooks) { local in
                                    Text("Replace “\(local.name)”").tag(RestoreDestination.replace(local.id))
                                }
                                Text("Don't Restore").tag(RestoreDestination.skip)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                } header: {
                    Text(headerText)
                } footer: {
                    Text("Replacing a book overwrites everything in it with the backup's copy. Adding a new book leaves your existing books untouched.")
                }
            }
            .navigationTitle("Restore Backup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Restore") {
                        if chosen.isEmpty {
                            showsMissing = true
                            Haptics.notify(.warning)
                        } else if replacedBookNames.isEmpty {
                            Task { await restore() }
                        } else {
                            isConfirmingReplace = true
                        }
                    }
                    .disabled(isRestoring)
                }
            }
            .confirmationDialog(replaceTitle, isPresented: $isConfirmingReplace, titleVisibility: .visible) {
                Button("Replace", role: .destructive) { Task { await restore() } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Everything currently in \(replacedBookNames.formatted(.list(type: .and))) will be overwritten. This can't be undone.")
            }
            .alert("Couldn't Restore the Backup", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("Copy Error Details") { UIPasteboard.general.string = errorMessage }
                Button("Close", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
            .onAppear(perform: chooseDefaults)
            .interactiveDismissDisabled(isRestoring)
        }
    }

    // MARK: - Choices

    private var headerText: String {
        if let date = contents.exportedAt {
            return "Backup from \(date.formatted(date: .abbreviated, time: .shortened))"
        }
        return "Backup"
    }

    /// A book in the file with the same ID as a local one replaces it by
    /// default; any other is added as a new book. An old single-book file
    /// replaces the open book, as importing always did.
    private func chooseDefaults() {
        guard destinations.isEmpty else { return }
        for archived in contents.books {
            if contents.isSingleBookLegacyFile, let active = accountStore.activeBook {
                destinations[archived.id] = .replace(active.id)
            } else if accountStore.availableBooks.contains(where: { $0.id == archived.id }) {
                destinations[archived.id] = .replace(archived.id)
            } else {
                destinations[archived.id] = .newBook
            }
        }
    }

    private func binding(for archived: ArchivedBook) -> Binding<RestoreDestination> {
        Binding(get: { destinations[archived.id] ?? .newBook },
                set: { destinations[archived.id] = $0 })
    }

    private var chosen: [(ArchivedBook, RestoreDestination)] {
        contents.books.compactMap { archived in
            let destination = destinations[archived.id] ?? .newBook
            return destination == .skip ? nil : (archived, destination)
        }
    }

    private var replacedBookNames: [String] {
        chosen.compactMap { _, destination in
            guard case .replace(let id) = destination else { return nil }
            return accountStore.availableBooks.first { $0.id == id }.map { "“\($0.name)”" }
        }
    }

    private var replaceTitle: String {
        replacedBookNames.count == 1 ? "Replace 1 Book?" : "Replace \(replacedBookNames.count) Books?"
    }

    private func summary(of archived: ArchivedBook) -> String {
        let data = archived.data
        return "\(data.transactions.count) transactions · \(data.accounts.count) accounts · \(data.templates.count) templates"
    }

    // MARK: - Restoring

    private func restore() async {
        // Two books from the file can't both replace the same local book.
        let targets = chosen.compactMap { _, destination -> UUID? in
            if case .replace(let id) = destination { return id } else { return nil }
        }
        guard Set(targets).count == targets.count else {
            errorMessage = "Two books in the backup are set to replace the same book. Choose a different option for one of them."
            return
        }

        isRestoring = true
        defer { isRestoring = false }
        do {
            for (archived, destination) in chosen {
                try await accountStore.restore(archived, to: destination, transactionStore: transactionStore)
            }
            onRestored()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
