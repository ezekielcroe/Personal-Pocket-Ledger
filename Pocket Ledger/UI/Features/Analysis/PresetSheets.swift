//
//  PresetSheets.swift
//  Pocket Ledger
//
//  Choosing, renaming and deleting saved Insights views.
//

import SwiftUI

// MARK: - Preset Picker Sheet

struct PresetPickerSheet: View {
    @EnvironmentObject var transactionStore: TransactionStore
    @Environment(\.dismiss) var dismiss

    @Binding var selectedPresetID: UUID?
    let onSelect: (InsightPreset) -> Void
    let onReset: () -> Void

    @State private var presetToEdit: InsightPreset?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        onReset()
                        dismiss()
                    } label: {
                        HStack {
                            Image(systemName: "square.grid.2x2").foregroundStyle(.tint)
                            Text("All Data")
                            Spacer()
                            if selectedPresetID == nil {
                                Image(systemName: "checkmark").foregroundStyle(.tint).fontWeight(.semibold)
                            }
                        }
                    }
                }

                if !transactionStore.insightPresets.isEmpty {
                    Section(header: Text("Saved Views")) {
                        ForEach(transactionStore.insightPresets) { preset in
                            Button {
                                onSelect(preset)
                                dismiss()
                            } label: {
                                HStack {
                                    Image(systemName: "bookmark.fill").foregroundStyle(.tint)
                                    Text(preset.name)
                                    Spacer()
                                    if selectedPresetID == preset.id {
                                        Image(systemName: "checkmark").foregroundStyle(.tint).fontWeight(.semibold)
                                    }
                                }
                            }
                            .swipeActions(edge: .leading) {
                                Button { presetToEdit = preset } label: {
                                    Label("Edit", systemImage: "pencil")
                                }
                                .tint(.accentColor)
                            }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    transactionStore.deletePreset(preset)
                                    if selectedPresetID == preset.id { onReset() }
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                } else {
                    Section {
                        Text("No saved views yet. Create one by applying filters and tapping 'Save View'.")
                            .foregroundColor(.secondary)
                            .font(.subheadline)
                    }
                }
            }
            .navigationTitle("Views")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(item: $presetToEdit) { preset in
                EditPresetSheet(preset: preset)
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Edit Preset Sheet

struct EditPresetSheet: View {
    @EnvironmentObject var transactionStore: TransactionStore
    @Environment(\.dismiss) var dismiss

    @AppStorage("currencySymbol") private var currencySymbol: String = "$"

    let preset: InsightPreset
    @State private var presetName: String
    @State private var showsMissing = false
    @FocusState private var isNameFieldFocused: Bool

    init(preset: InsightPreset) {
        self.preset = preset
        _presetName = State(initialValue: preset.name)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("View Name")) {
                    TextField("e.g. Monthly spending", text: $presetName)
                        .focused($isNameFieldFocused)
                        .submitLabel(.done)
                        .onSubmit { attemptSave() }
                    if showsMissing && isNameEmpty {
                        MissingFieldNote(text: "Enter a name for this view")
                    }
                }

                Section(
                    header: Text("Filter Summary"),
                    footer: Text("To change filters, apply the view and modify filters from the main screen.")
                ) {
                    PresetFilterSummary(preset: preset, currencySymbol: currencySymbol)
                }
            }
            .navigationTitle("Edit View")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { attemptSave() }
                        .fontWeight(.semibold)
                }
            }
            .onAppear { isNameFieldFocused = true }
        }
        .presentationDetents([.medium])
    }

    private var isNameEmpty: Bool {
        presetName.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// Saves a new name, closes when nothing changed, and says what's
    /// missing when the name is empty.
    private func attemptSave() {
        if isNameEmpty {
            showsMissing = true
            Haptics.notify(.warning)
        } else if presetName == preset.name {
            dismiss()
        } else {
            saveChanges()
        }
    }

    private func saveChanges() {
        var updatedPreset = preset
        updatedPreset.name = presetName
        transactionStore.savePreset(updatedPreset)
        dismiss()
    }
}
