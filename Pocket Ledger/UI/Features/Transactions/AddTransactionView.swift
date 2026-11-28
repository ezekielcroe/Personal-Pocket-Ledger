import SwiftUI
import UIKit

/// The transaction form. Design intent ("Capture is the job"): the user
/// still makes every decision — type, amount, account, category — but the
/// form removes mechanical effort around those decisions: the last-used
/// account is pre-selected, common categories are one tap away, past
/// remarks complete as you type, and "Last time" offers (never applies)
/// what you did the previous time.
struct AddTransactionView: View {
    @EnvironmentObject var transactionStore: TransactionStore
    @EnvironmentObject var accountStore: AccountStore
    @Environment(\.dismiss) var dismiss
    @AppStorage("currencySymbol") var currencySymbol: String = "$"

    // Mode
    let initialType: TransactionType?
    let template: TransactionTemplate?
    let editingTransaction: Transaction?
    /// When set, the form opens pre-filled as a NEW transaction (date = today).
    let duplicatingTransaction: Transaction?

    @State var linkedTransaction: Transaction?

    // MARK: - Form State
    @State var type: TransactionType

    // Transaction Data
    @State var accountID: UUID?
    @State var transferTargetAccountID: UUID?
    @State var categoryID: UUID?
    @State var amountString: String = ""
    @State var date: Date = Date()
    @State var isOutlier: Bool = false
    @State var remark: String = ""

    // Autocomplete suggestions for the remark field
    @State var remarkSuggestionList: [RemarkSuggestion] = []

    // Template State
    @State var isShowingTemplateSheet: Bool = false
    @State var templateName: String = ""

    // Sheet State (Half-Menu Triggers)
    @State var showAccountPicker = false
    @State var showTransferTargetPicker = false
    @State var showCategoryPicker = false

    // Batch entry ("Save &")
    @State var savedBanner: SavedBanner?
    @State var sessionSavedCount = 0

    struct SavedBanner: Equatable {
        let id = UUID()
        let text: String
    }

    // MARK: - Focus State
    enum Field: Hashable {
        case amount
        case remark
    }

    @FocusState var focusedField: Field?

    // MARK: - Initialiser
    init(initialType: TransactionType? = nil,
         template: TransactionTemplate? = nil,
         editingTransaction: Transaction? = nil,
         duplicatingTransaction: Transaction? = nil) {

        self.initialType = initialType
        self.template = template
        self.editingTransaction = editingTransaction
        self.duplicatingTransaction = duplicatingTransaction

        // 1. Determine Initial Type
        var startType: TransactionType = .outflow
        if let edit = editingTransaction {
            startType = edit.type
        } else if let dup = duplicatingTransaction {
            startType = dup.type
        } else if let tpl = template {
            startType = tpl.type
        } else if let t = initialType {
            startType = t
        }
        _type = State(initialValue: startType)

        // 2. Pre-fill Data
        if let edit = editingTransaction {
            _accountID = State(initialValue: edit.accountID)
            _categoryID = State(initialValue: edit.categoryID)
            _amountString = State(initialValue: Self.plainAmount(edit.amount))
            _date = State(initialValue: edit.date)
            _isOutlier = State(initialValue: edit.isOutlier)
            _remark = State(initialValue: edit.remark)
            // Note: Transfer target is loaded in onAppear via the linked transaction
        } else if let dup = duplicatingTransaction {
            // Copy everything except the date, which defaults to today.
            _accountID = State(initialValue: dup.accountID)
            _categoryID = State(initialValue: dup.categoryID)
            _amountString = State(initialValue: Self.plainAmount(dup.amount))
            _isOutlier = State(initialValue: dup.isOutlier)
            _remark = State(initialValue: dup.remark)
            // Note: If this is one leg of a transfer, onAppear resolves the
            // partner leg and switches the form into Transfer mode.
        } else if let tpl = template {
            _accountID = State(initialValue: tpl.accountID)
            _categoryID = State(initialValue: tpl.categoryID)
            _isOutlier = State(initialValue: tpl.isOutlier)
            _remark = State(initialValue: tpl.remark)
            _transferTargetAccountID = State(initialValue: tpl.transferTargetAccountID)
        }
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            Form {
                // SECTION 1: TYPE — chosen before the amount, so the account
                // and category steps that follow already know the rules.
                if editingTransaction == nil {
                    Section {
                        Picker("Type", selection: $type) {
                            ForEach(TransactionType.allCases) { t in
                                Text(t.rawValue.capitalized).tag(t)
                            }
                        }
                        .pickerStyle(SegmentedPickerStyle())
                    }
                }

                // SECTION 2: AMOUNT
                Section(header: Text("Amount")) {
                    VStack(spacing: 4) {
                        TextField("0.00", text: $amountString)
                            .keyboardType(.decimalPad)
                            .font(.system(size: 44, weight: .bold))
                            .multilineTextAlignment(.center)
                            .focused($focusedField, equals: .amount)
                            .foregroundColor(amountColor)
                            .onSubmit {
                                // Hardware keyboards; the on-screen pad uses "Next".
                                handleAmountSubmit()
                            }

                        // Live result while a calculation is being typed.
                        if let preview = amountPreview {
                            Text(preview.text)
                                .font(.subheadline.monospacedDigit())
                                .foregroundColor(preview.isValid ? .secondary : .orange)
                                .transition(.opacity)
                        }
                    }
                }
                .listRowBackground(Color.clear)

                // SECTION 3: ACCOUNT
                Section {
                    if editingTransaction != nil, linkedTransaction != nil {
                        // If editing a linked transfer, show a locked label
                        HStack {
                            Text("Transaction Type")
                            Spacer()
                            HStack {
                                Image(systemName: "link")
                                Text("Linked Transfer")
                            }
                            .foregroundColor(.secondary)
                        }
                    }

                    if type == .transfer {
                        pickerRow(label: "From Account", value: accountName(for: accountID)) {
                            showAccountPicker = true
                        }
                        pickerRow(label: "To Account", value: accountName(for: transferTargetAccountID)) {
                            showTransferTargetPicker = true
                        }
                    } else {
                        pickerRow(label: "Account", value: accountName(for: accountID)) {
                            showAccountPicker = true
                        }
                    }
                }

                // SECTION 4: CATEGORY — common categories as one-tap chips,
                // with the full searchable list behind "More".
                if type != .transfer {
                    Section(header: Text("Category")) {
                        let chips = categoryChips
                        if chips.isEmpty {
                            pickerRow(label: "Category", value: categoryName(for: categoryID)) {
                                showCategoryPicker = true
                            }
                        } else {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(chips) { category in
                                        CategoryChip(category: category,
                                                     isSelected: category.id == categoryID) {
                                            selectCategory(category.id)
                                        }
                                    }
                                    if showsMoreCategoriesChip(besides: chips) {
                                        Button {
                                            showCategoryPicker = true
                                        } label: {
                                            Label("More", systemImage: "ellipsis")
                                                .font(.subheadline)
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 7)
                                                .overlay(Capsule().strokeBorder(Color.secondary.opacity(0.4)))
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel("More categories")
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                            .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))
                        }
                    }
                }

                // SECTION 5: REMARK
                Section(header: Text("Remark")) {
                    TextField("Optional — payee or note", text: $remark)
                        .focused($focusedField, equals: .remark)
                        .submitLabel(.done)
                        .autocorrectionDisabled()
                        .onSubmit(handleRemarkSubmit)
                        .onKeyPress(.tab) {
                            // Hardware keyboards (iPad / Mac): Tab completes
                            // the top suggestion — prefix matches only.
                            if let top = acceptableSuggestion {
                                applyRemarkSuggestion(top)
                                return .handled
                            }
                            return .ignored
                        }

                    if focusedField == .remark {
                        ForEach(remarkSuggestionList) { suggestion in
                            Button {
                                applyRemarkSuggestion(suggestion)
                            } label: {
                                suggestionRow(suggestion)
                            }
                        }
                    }

                    lastTimeHint
                }

                // SECTION 6: DATE
                Section {
                    HStack(spacing: 12) {
                        dateChip("Yesterday", isSelected: Calendar.current.isDateInYesterday(date)) {
                            date = Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()
                        }
                        dateChip("Today", isSelected: Calendar.current.isDateInToday(date)) {
                            date = Date()
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 10, leading: 20, bottom: 0, trailing: 20))
                    .listRowBackground(Color.clear)

                    DatePicker("Date", selection: $date, displayedComponents: [.date])
                }

                // SECTION 7: OPTIONS
                Section(header: Text("Options")) {
                    Toggle("Flag as Outlier", isOn: $isOutlier)

                    if editingTransaction == nil {
                        Button {
                            templateName = ""
                            isShowingTemplateSheet = true
                        } label: {
                            Text("Save as Template")
                        }
                    }
                }
            }
            .formToolbar(
                title: navTitle,
                canSave: canSave,
                onSave: { saveTransaction(shouldDismiss: true) },
                onCancel: { dismiss() },
                onSaveAndNew: editingTransaction == nil ? { saveAndAddAnother() } : nil,
                disabledReason: saveBlockedReason,
                allowsInteractiveDismiss: isPristine
            )
            .overlay(alignment: .top) { savedBannerView }
            .toolbar {
                // Operators only make sense in the amount field; the remark
                // field gets a plain Done.
                ToolbarItemGroup(placement: .keyboard) {
                    if focusedField == .amount {
                        HStack(spacing: 18) {
                            operatorButton("plus", insert: "+", label: "Plus")
                            operatorButton("minus", insert: "-", label: "Minus")
                            operatorButton("multiply", insert: "*", label: "Times")
                            operatorButton("divide", insert: "/", label: "Divided by")
                        }
                        .font(.body.weight(.bold))
                        Spacer()
                        Button("Next") { handleAmountSubmit() }
                            .fontWeight(.bold)
                    } else {
                        Spacer()
                        Button("Done") {
                            remark = remark.trimmingCharacters(in: .whitespaces)
                            focusedField = nil
                        }
                        .fontWeight(.bold)
                    }
                }
            }
            .alert("Save Template", isPresented: $isShowingTemplateSheet) {
                TextField("Template Name", text: $templateName)
                Button("Save") { saveTemplate() }
                    .disabled(templateName.trimmedName.isEmpty)
                Button("Cancel", role: .cancel) { }
            } message: {
                Text("Enter a name for this template.")
            }
            .sheet(isPresented: $showAccountPicker) {
                advanceAfterAccountSelection()
            } content: {
                NavigationStack {
                    // Filter accounts based on transaction type
                    SelectionView(
                        title: type == .transfer ? "From Account" : "Account",
                        items: accountsForSourceSelection,
                        selectedID: $accountID
                    )
                }
                .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $showTransferTargetPicker) {
                advanceAfterTransferTargetSelection()
            } content: {
                NavigationStack {
                    // All accounts except the source (Debt accounts ARE valid targets)
                    SelectionView(
                        title: "To Account",
                        items: accountStore.accounts.filter { $0.id != accountID && !$0.isArchived },
                        selectedID: $transferTargetAccountID
                    )
                }
                .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $showCategoryPicker) {
                advanceAfterCategorySelection()
            } content: {
                NavigationStack {
                    SelectionView(title: "Category", items: filteredCategories, selectedID: $categoryID)
                }
                .presentationDetents([.medium, .large])
            }
            .onAppear {
                if amountString.isEmpty && editingTransaction == nil {
                    focusedField = .amount
                }
                // If editing one leg of a transfer, resolve the partner leg.
                // The outflow leg is always the "From" side, so orientation
                // is correct no matter which leg was tapped in the list.
                if let edit = editingTransaction,
                   let linkedID = edit.linkedTransactionID,
                   let partner = transactionStore.transactions.first(where: { $0.id == linkedID }) {
                    self.linkedTransaction = partner
                    self.type = .transfer // Ensure UI shows as transfer
                    if edit.type == .outflow {
                        self.accountID = edit.accountID
                        self.transferTargetAccountID = partner.accountID
                    } else {
                        self.accountID = partner.accountID
                        self.transferTargetAccountID = edit.accountID
                    }
                }
                // A category whose type was changed after this transaction
                // was recorded (or that was deleted) isn't offered under
                // this type, so ask for a new one rather than keep it.
                if let edit = editingTransaction, edit.linkedTransactionID == nil,
                   !hasUsableCategory(edit) {
                    categoryID = nil
                }
                // If duplicating one leg of a transfer, reconstruct the
                // whole transfer. The outflow leg is always the "From" side,
                // so orientation is correct no matter which leg was swiped.
                if let dup = duplicatingTransaction,
                   let linkedID = dup.linkedTransactionID,
                   let partner = transactionStore.transactions.first(where: { $0.id == linkedID }) {
                    self.type = .transfer
                    if dup.type == .outflow {
                        self.accountID = dup.accountID
                        self.transferTargetAccountID = partner.accountID
                    } else {
                        self.accountID = partner.accountID
                        self.transferTargetAccountID = dup.accountID
                    }
                }
                // A template or duplicate may carry selections that are no
                // longer allowed (e.g. the account has since become a Goal,
                // or was archived). Clear them so the form shows "Select",
                // then pre-select the last-used account if none is set.
                if editingTransaction == nil {
                    clearInvalidSelections()
                    applyDefaultAccountIfNeeded()
                }
            }
            // Account and category rules depend on the type. Without this,
            // picking a Goal account under Inflow and then switching to
            // Outflow would save an outflow from a Goal — bypassing the lock.
            .onChange(of: type) { _, _ in
                if editingTransaction == nil {
                    clearInvalidSelections()
                    applyDefaultAccountIfNeeded()
                }
                refreshRemarkSuggestions()
            }
            .onChange(of: remark) { _, _ in
                refreshRemarkSuggestions()
            }
            .onChange(of: categoryID) { _, _ in
                refreshRemarkSuggestions()
            }
            .onChange(of: focusedField) { _, newValue in
                if newValue == .remark {
                    refreshRemarkSuggestions()
                }
            }
        }
    }

}
