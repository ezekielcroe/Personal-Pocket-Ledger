//
//  BucketsView.swift
//  Pocket Ledger
//
//  Buckets: named umbrellas over Who, Place, Tags and Notes.
//  Contains the management list and the editor.
//

import SwiftUI


// MARK: - Term Syntax Help

/// Shared explanation of bucket term syntax (see RemarkMatcher).
private let bucketTermSyntaxHelp = """
star — words starting with "star" in any field (Starbucks, not Mustard)
"bar" — only the word bar (not Barber)
joe's coffee — those words, in order
#work — exactly the tag work; #date night works too
who:sam — only in Who; place:ion — only in Place
*bean — anywhere, even mid-word (Coffeebean)
"""

// MARK: - Manage Buckets

struct ManageBucketsView: View {
    @EnvironmentObject var transactionStore: TransactionStore
    @State private var showingAddSheet = false
    /// Distinct remarks, tokenized once, for per-bucket match counts.
    @State private var corpus: RemarkCorpus?

    var body: some View {
        List {
            if transactionStore.remarkBuckets.isEmpty {
                Section(footer: Text("A bucket groups transactions under one name. \"Coffee\" with the terms starbucks, *bean and #coffee counts every transaction whose Who, Place, Tags or Note matches any of them.")) {
                    Text("No buckets yet")
                        .foregroundColor(.secondary)
                }
            } else {
                Section(footer: Text("A transaction counts toward a bucket if its Who, Place, Tags or Note matches any of the bucket's terms. One transaction can fall into several buckets. Counts cover all time.")) {
                    ForEach(sortedBuckets) { bucket in
                        NavigationLink(destination: EditBucketView(bucket: bucket)) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(bucket.name)
                                        .font(.body)
                                    Text(bucket.terms.joined(separator: ", "))
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                if let count = matchCount(for: bucket) {
                                    Text("\(count)")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                        .accessibilityLabel("\(count) transactions")
                                }
                            }
                        }
                    }
                    .onDelete(perform: deleteBuckets)
                }
            }
        }
        .navigationTitle("Buckets")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingAddSheet = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("New bucket")
            }
        }
        .sheet(isPresented: $showingAddSheet) {
            NavigationStack {
                EditBucketView(bucket: nil)
            }
        }
        .onAppear { corpus = transactionStore.remarkCorpus() }
        .onChange(of: transactionStore.transactions) { _, _ in corpus = transactionStore.remarkCorpus() }
    }

    private var sortedBuckets: [RemarkBucket] {
        transactionStore.remarkBuckets
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func matchCount(for bucket: RemarkBucket) -> Int? {
        guard let corpus else { return nil }
        return corpus.entries(matchingAnyOf: RemarkMatcher.parse(bucket.terms)).reduce(0) { $0 + $1.count }
    }

    private func deleteBuckets(at offsets: IndexSet) {
        let targets = offsets.map { sortedBuckets[$0] }
        for bucket in targets {
            transactionStore.deleteBucket(bucket)
        }
    }
}

// MARK: - Edit / Create Bucket

struct EditBucketView: View {
    @EnvironmentObject var transactionStore: TransactionStore
    @Environment(\.dismiss) var dismiss

    /// nil = creating a new bucket.
    let bucket: RemarkBucket?

    @State private var name: String = ""
    @State private var terms: [String] = []
    @State private var newTerm: String = ""
    @State private var showsMissing = false
    @State private var corpus: RemarkCorpus?
    @FocusState private var isTermFieldFocused: Bool

    init(bucket: RemarkBucket?) {
        self.bucket = bucket
        _name = State(initialValue: bucket?.name ?? "")
        _terms = State(initialValue: bucket?.terms ?? [])
    }

    var body: some View {
        Form {
            Section(header: Text("Name")) {
                TextField("e.g. Coffee", text: $name)
                if showsMissing, let missing = missingReason {
                    MissingFieldNote(text: missing)
                }
            }

            Section(header: Text("Terms"), footer: Text(bucketTermSyntaxHelp)) {
                ForEach(terms, id: \.self) { term in
                    HStack {
                        Text(term)
                        Spacer()
                        termCountLabel(for: term)
                    }
                    .accessibilityElement(children: .combine)
                }
                .onDelete { offsets in
                    terms.remove(atOffsets: offsets)
                }

                HStack {
                    TextField("Add a term...", text: $newTerm)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .focused($isTermFieldFocused)
                        .submitLabel(.done)
                        .onSubmit { addTerm(newTerm) }
                    if !newTerm.isEmpty {
                        termCountLabel(for: newTerm)
                        Button {
                            addTerm(newTerm)
                        } label: {
                            Image(systemName: "plus.circle.fill")
                                .foregroundStyle(Color.confirmed)
                        }
                        .disabled(RemarkMatcher.parse(newTerm) == nil)
                        .accessibilityLabel("Add term")
                    }
                }

                // Suggestions from words and #tags you've already used
                if isTermFieldFocused {
                    ForEach(termSuggestions, id: \.self) { suggestion in
                        Button {
                            addTerm(suggestion)
                        } label: {
                            HStack {
                                Image(systemName: suggestion.hasPrefix("#") ? "number" : "clock.arrow.circlepath")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Text(suggestion)
                                    .foregroundColor(.primary)
                                Spacer()
                                termCountLabel(for: suggestion)
                            }
                        }
                    }
                }
            }

            previewSection
        }
        .navigationTitle(bucket == nil ? "New Bucket" : "Edit Bucket")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    if canSave { save() } else { showsMissing = true; Haptics.notify(.warning) }
                }
            }
        }
        .onAppear {
            if corpus == nil { corpus = transactionStore.remarkCorpus() }
        }
    }

    // MARK: - Preview

    /// Terms being previewed: the saved list plus the one being typed, so
    /// you can see what a term would catch before adding it.
    private var previewTerms: [RemarkTerm] {
        RemarkMatcher.parse(terms + [newTerm])
    }

    @ViewBuilder
    private var previewSection: some View {
        if let corpus, !previewTerms.isEmpty {
            let matches = corpus.entries(matchingAnyOf: previewTerms)
            let total = matches.reduce(0) { $0 + $1.count }
            Section {
                if matches.isEmpty {
                    Text("Nothing matches yet")
                        .foregroundColor(.secondary)
                } else {
                    ForEach(matches.prefix(8), id: \.remark) { entry in
                        HStack {
                            RemarkText.styled(entry.remark)
                                .lineLimit(1)
                            Spacer()
                            Text("×\(entry.count)")
                                .font(.caption.monospacedDigit())
                                .foregroundColor(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    if matches.count > 8 {
                        Text("and \(matches.count - 8) more")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            } header: {
                Text("Preview — \(total) transaction\(total == 1 ? "" : "s"), all time")
            } footer: {
                Text("Check this list for anything that doesn't belong. A term that's too loose can be tightened with quotes (\"bar\") or replaced by a #tag.")
            }
        }
    }

    /// "42", "no matches" (in the caution colour) or "invalid" for a term.
    @ViewBuilder
    private func termCountLabel(for raw: String) -> some View {
        if let term = RemarkMatcher.parse(raw) {
            if let corpus {
                let count = corpus.count(matching: term)
                Text(count == 0 ? "no matches" : "\(count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(count == 0 ? Color.caution : Color.secondary)
                    .accessibilityLabel(count == 0 ? "no matches" : "\(count) transactions")
            }
        } else {
            Label("Not a valid term", systemImage: "exclamationmark.circle")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Logic

    private var termSuggestions: [String] {
        let typed = newTerm.trimmingCharacters(in: .whitespaces)
        let candidates = typed.hasPrefix("#")
            ? transactionStore.remarkTagSuggestions(completing: typed)
            : transactionStore.remarkWordSuggestions(completing: typed)
        return candidates
            .map { $0.lowercased() }
            .filter { candidate in
                !terms.contains { $0.caseInsensitiveCompare(candidate) == .orderedSame }
            }
    }

    private var canSave: Bool { missingReason == nil }

    private var missingReason: String? {
        if name.trimmingCharacters(in: .whitespaces).isEmpty { return "Enter a bucket name" }
        if terms.isEmpty { return "Add at least one term" }
        return nil
    }

    private func addTerm(_ raw: String) {
        let term = raw.trimmingCharacters(in: .whitespaces).lowercased()
        guard !term.isEmpty, RemarkMatcher.parse(term) != nil else { return }
        guard !terms.contains(where: { $0.caseInsensitiveCompare(term) == .orderedSame }) else {
            newTerm = ""
            return
        }
        terms.append(term)
        newTerm = ""
        isTermFieldFocused = true
    }

    private func save() {
        var updated = bucket ?? RemarkBucket(name: "", terms: [])
        updated.name = name.trimmingCharacters(in: .whitespaces)
        updated.terms = terms
        transactionStore.saveBucket(updated)
        dismiss()
    }
}

// Bucket details now open in InsightDrillDownView, which shows the same
// transactions as the bucket's row on the Insights page.
