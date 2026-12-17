//
//  TransactionDetailsSettingsView.swift
//  Pocket Ledger
//
//  Which detail fields the transaction form shows (Who, Place, Tags, Note),
//  and the tool that turns older remarks into tags for good.
//

import SwiftUI

/// The form's field switches. Turning a field off only hides it: its data
/// stays, a transaction that already has a value still shows the field, and
/// Insights keeps the matching breakdown whenever data exists.
enum DetailFieldSettings {
    static let whoKey = "detailFieldWho"
    static let placeKey = "detailFieldPlace"
    static let tagsKey = "detailFieldTags"
    static let noteKey = "detailFieldNote"
}

struct TransactionDetailsSettingsView: View {
    @EnvironmentObject var transactionStore: TransactionStore
    @AppStorage(DetailFieldSettings.whoKey) private var showsWho = true
    @AppStorage(DetailFieldSettings.placeKey) private var showsPlace = false
    @AppStorage(DetailFieldSettings.tagsKey) private var showsTags = true
    @AppStorage(DetailFieldSettings.noteKey) private var showsNote = true

    var body: some View {
        Form {
            Section {
                Toggle("Who", isOn: $showsWho)
                Toggle("Place", isOn: $showsPlace)
                Toggle("Tags", isOn: $showsTags)
                Toggle("Note", isOn: $showsNote)
            } header: {
                Text("Fields on the Form")
            } footer: {
                Text("Who is the person or business, Place is where, and Tags say why. Separate several people or tags with commas. Turning a field off hides it on new transactions; nothing already saved is deleted.")
            }

            Section {
                NavigationLink("Convert Remarks to Tags") { ConvertRemarksView() }
            } footer: {
                Text("Remarks saved before these fields existed already count as tags in Insights. Converting moves them into the Tags field for good.")
            }
        }
        .navigationTitle("Transaction Details")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Convert Remarks to Tags

/// Previews each older remark as the tags it becomes, then moves it from
/// Note into Tags once the user confirms.
struct ConvertRemarksView: View {
    @EnvironmentObject var transactionStore: TransactionStore
    @State private var isConfirming = false
    @State private var convertedCount: Int?

    /// Distinct older remarks, most used first, with the tags they become.
    private var previews: [(remark: String, tags: [String], count: Int)] {
        var byRemark: [String: (remark: String, tags: [String], count: Int)] = [:]
        for tx in candidates {
            let key = tx.remark.lowercased()
            if byRemark[key] == nil {
                byRemark[key] = (tx.remark, DetailFields.tags(fromRemark: tx.remark), 0)
            }
            byRemark[key]?.count += 1
        }
        return byRemark.values.sorted {
            $0.count != $1.count ? $0.count > $1.count : $0.remark < $1.remark
        }
    }

    /// One per transfer (its outflow leg), so counts match what was recorded.
    private var candidates: [Transaction] {
        transactionStore.convertibleRemarkTransactions
            .filter { $0.linkedTransactionID == nil || $0.type == .outflow }
    }

    var body: some View {
        let previews = previews
        List {
            if let convertedCount {
                Section {
                    Label("Converted \(convertedCount) transaction\(convertedCount == 1 ? "" : "s")",
                          systemImage: "checkmark.circle.fill")
                        .foregroundStyle(Color.confirmed)
                }
            }
            if previews.isEmpty {
                if convertedCount == nil {
                    ContentUnavailableView("No Remarks to Convert", systemImage: "tag",
                                           description: Text("Every transaction with a remark already uses Who, Place or Tags."))
                }
            } else {
                Section {
                    ForEach(previews, id: \.remark) { preview in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(preview.remark)
                            Text("Tags: \(DetailFields.text(of: preview.tags)) · \(preview.count) transaction\(preview.count == 1 ? "" : "s")")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    Text("Remark and the Tags It Becomes")
                } footer: {
                    Text("The remark moves out of Note. Edit any transaction afterwards to move a tag into Who or Place.")
                }
            }
        }
        .navigationTitle("Convert Remarks")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !previews.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Button("Convert") { isConfirming = true }
                }
            }
        }
        .confirmationDialog("Convert \(candidates.count) Remarks to Tags?", isPresented: $isConfirming,
                            titleVisibility: .visible) {
            Button("Convert \(candidates.count) Remarks") {
                convertedCount = transactionStore.convertRemarksToTags()
                Haptics.notify(.success)
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Each remark moves from Note into Tags. Back up first if you might want the old remarks back.")
        }
    }
}

extension TransactionStore {
    /// Transactions with a remark saved before Who, Place and Tags existed.
    /// Reconciliation plugs are left alone.
    var convertibleRemarkTransactions: [Transaction] {
        let plugs = systemCategoryIDs(for: .reconciliationAdjustment)
        return transactions.filter { tx in
            !plugs.contains(tx.categoryID) &&
            !tx.remark.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !DetailFields.hasFields(who: tx.who, place: tx.place, tags: tx.tags)
        }
    }

    /// Moves every older remark from Note into Tags. Returns how many
    /// transactions changed (a transfer's two legs count once).
    @discardableResult
    func convertRemarksToTags() -> Int {
        let ids = Set(convertibleRemarkTransactions.map(\.id))
        guard !ids.isEmpty else { return 0 }
        var updated = transactions
        var changed = 0
        for index in updated.indices where ids.contains(updated[index].id) {
            let tx = updated[index]
            updated[index].tags = DetailFields.tags(fromRemark: tx.remark)
            updated[index].remark = ""
            if tx.linkedTransactionID == nil || tx.type == .outflow { changed += 1 }
        }
        transactions = updated
        save()
        return changed
    }
}
