import SwiftUI
import UIKit

/// The transaction form. Design intent ("Capture is the job"): the user
/// still makes every decision — type, amount, account, category — but the
/// form removes mechanical effort around those decisions: the last-used
/// account is pre-selected, common categories are one tap away, past values
/// complete in the keyboard bar, and "Last time" offers (never applies)
/// what you did the previous time.
///
/// Layout (Pattern 3, Form): a header with type and amount; one row for
/// account and date; category chips; then the detail fields switched on in
/// Settings (Who, Place, Tags, Note). Rarely used options live in the "…"
/// menu. Typing never adds rows: suggestions sit in the keyboard bar.
///
/// Opened from the Add tab, type and account are already chosen ("settled"):
/// the type switch goes and the account is a fixed label beside the date.
/// Edits, duplicates, Move to a Goal and templates whose account no longer
/// fits use the full form.
struct AddTransactionView: View {
    @EnvironmentObject var transactionStore: TransactionStore
    @EnvironmentObject var accountStore: AccountStore
    @Environment(\.dismiss) var dismiss
    @AppStorage("currencySymbol") var currencySymbol: String = "$"

    // Which detail fields the form shows (Settings › Transaction Details).
    @AppStorage(DetailFieldSettings.whoKey) var settingShowsWho = true
    @AppStorage(DetailFieldSettings.placeKey) var settingShowsPlace = false
    @AppStorage(DetailFieldSettings.tagsKey) var settingShowsTags = true
    @AppStorage(DetailFieldSettings.noteKey) var settingShowsNote = true

    // Mode
    let initialType: TransactionType?
    let template: TransactionTemplate?
    let editingTransaction: Transaction?
    /// When set, the form opens pre-filled as a NEW transaction (date = today).
    let duplicatingTransaction: Transaction?
    /// "Move to a Goal" from Insights: a transfer with the amount filled in
    /// and the To picker open, offering only Goal accounts.
    let movesToGoal: Bool
    /// Opened with type and account already chosen (the Add tab, or a
    /// template). See `isSettled`.
    let opensSettled: Bool

    @State var linkedTransaction: Transaction?

    // MARK: - Form State
    @State var type: TransactionType

    // Transaction Data
    @State var accountID: UUID?
    /// True while the account is the pre-selected last-used one, so
    /// "Last time" may still replace it.
    @State var accountIsDefault = false
    @State var transferTargetAccountID: UUID?
    @State var categoryID: UUID?
    @State var amountString: String = ""
    @State var date: Date = Date()
    @State var isOutlier: Bool = false
    @State var whoText: String = ""
    @State var placeText: String = ""
    @State var tagsText: String = ""
    /// The Note (stored as `remark`).
    @State var remark: String = ""

    /// Suggestions for the focused field, shown in the keyboard bar.
    @State var fieldSuggestions: [FieldSuggestion] = []

    // Template State
    @State var isShowingTemplateSheet: Bool = false
    @State var templateName: String = ""

    // Sheets
    @State var showAccountPicker = false
    @State var showTransferTargetPicker = false
    @State var showCategoryPicker = false
    @State var showDatePicker = false
    @State var showFieldSettings = false

    // Batch entry ("Save &")
    @State var savedBanner: SavedBanner?
    @State var sessionSavedCount = 0

    struct SavedBanner: Equatable {
        let id = UUID()
        let text: String
    }

    // MARK: - Focus State
    /// In on-screen order; Return moves through them (see `nextField`).
    enum Field: Hashable, CaseIterable {
        case amount, who, place, tags, note
    }

    @FocusState var focusedField: Field?

    // MARK: - Initialiser
    init(initialType: TransactionType? = nil,
         template: TransactionTemplate? = nil,
         editingTransaction: Transaction? = nil,
         duplicatingTransaction: Transaction? = nil,
         goalTransferAmount: Decimal? = nil,
         accountID: UUID? = nil) {

        self.initialType = initialType
        self.template = template
        self.editingTransaction = editingTransaction
        self.duplicatingTransaction = duplicatingTransaction
        self.movesToGoal = goalTransferAmount != nil
        self.opensSettled = editingTransaction == nil && duplicatingTransaction == nil
            && goalTransferAmount == nil && (accountID != nil || template?.accountID != nil)

        // 1. Determine Initial Type
        var startType: TransactionType = .outflow
        if let edit = editingTransaction {
            startType = edit.type
        } else if let dup = duplicatingTransaction {
            startType = dup.type
        } else if let tpl = template {
            startType = tpl.type
        } else if goalTransferAmount != nil {
            startType = .transfer
        } else if let t = initialType {
            startType = t
        }
        _type = State(initialValue: startType)

        // 2. Pre-fill Data
        let source: Transaction? = editingTransaction ?? duplicatingTransaction
        if let source {
            _accountID = State(initialValue: source.accountID)
            _categoryID = State(initialValue: source.categoryID)
            _amountString = State(initialValue: Self.plainAmount(source.amount))
            _isOutlier = State(initialValue: source.isOutlier)
            _remark = State(initialValue: source.remark)
            _whoText = State(initialValue: DetailFields.text(of: source.who))
            _placeText = State(initialValue: source.place)
            _tagsText = State(initialValue: DetailFields.text(of: source.tags))
            // A duplicate keeps today's date. If either is one leg of a
            // transfer, onAppear resolves the partner leg.
            if editingTransaction != nil { _date = State(initialValue: source.date) }
        } else if let tpl = template {
            _accountID = State(initialValue: tpl.accountID)
            _categoryID = State(initialValue: tpl.categoryID)
            _isOutlier = State(initialValue: tpl.isOutlier)
            _remark = State(initialValue: tpl.remark)
            _whoText = State(initialValue: DetailFields.text(of: tpl.who))
            _placeText = State(initialValue: tpl.place)
            _tagsText = State(initialValue: DetailFields.text(of: tpl.tags))
            _transferTargetAccountID = State(initialValue: tpl.transferTargetAccountID)
        } else if let goalTransferAmount {
            _amountString = State(initialValue: Self.plainAmount(goalTransferAmount))
        }
        if let accountID, editingTransaction == nil, duplicatingTransaction == nil {
            _accountID = State(initialValue: accountID)
        }
    }

    /// Type and account were chosen before the form opened, and the
    /// account still fits. A template whose account was archived or changed
    /// type loses it on appear, and the form falls back to its full layout.
    var isSettled: Bool { opensSettled && accountID != nil }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                Form {
                    headerSection
                    accountAndDateSection
                    if type != .transfer {
                        categorySection
                    }
                    if !visibleDetailFields.isEmpty {
                        detailsSection
                    }
                }
                // The focused field always sits above the keyboard.
                .onChange(of: focusedField) { _, field in
                    guard let field else { return }
                    withMotion { proxy.scrollTo(field, anchor: .center) }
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
                ToolbarItem(placement: .primaryAction) { optionsMenu }
                ToolbarItemGroup(placement: .keyboard) { keyboardBar }
            }
            .alert("Save as Template", isPresented: $isShowingTemplateSheet) {
                TextField("Template name", text: $templateName)
                Button("Save Template") { saveTemplate() }
                Button("Cancel", role: .cancel) { }
            } message: {
                Text("Name this template. It starts from Who, the Note or the category.")
            }
            .sheet(isPresented: $showAccountPicker) {
                advanceAfterAccountSelection()
            } content: {
                NavigationStack {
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
                    // All accounts except the source (Debt accounts ARE
                    // valid targets); only Goals for "Move to a Goal".
                    SelectionView(
                        title: movesToGoal ? "Goal" : "To Account",
                        items: transferTargets,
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
            .sheet(isPresented: $showDatePicker) {
                datePickerSheet
            }
            .sheet(isPresented: $showFieldSettings) {
                NavigationStack {
                    TransactionDetailsSettingsView()
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { showFieldSettings = false }
                            }
                        }
                }
            }
            .onAppear(perform: prepareOnAppear)
            // Account and category rules depend on the type. Without this,
            // picking a Goal account under Inflow and then switching to
            // Outflow would save an outflow from a Goal — bypassing the lock.
            .onChange(of: type) { _, _ in
                if editingTransaction == nil {
                    clearInvalidSelections()
                    applyDefaultAccountIfNeeded()
                }
                refreshSuggestions()
            }
            .onChange(of: whoText) { _, _ in refreshSuggestions() }
            .onChange(of: placeText) { _, _ in refreshSuggestions() }
            .onChange(of: tagsText) { _, _ in refreshSuggestions() }
            .onChange(of: remark) { _, _ in refreshSuggestions() }
            .onChange(of: categoryID) { _, _ in refreshSuggestions() }
            .onChange(of: focusedField) { _, _ in refreshSuggestions() }
        }
    }

    // MARK: - Appear

    func prepareOnAppear() {
        if amountString.isEmpty && editingTransaction == nil {
            focusedField = .amount
        }
        // Editing or duplicating one leg of a transfer: resolve the partner
        // leg. The outflow leg is always the "From" side, so orientation is
        // correct no matter which leg was tapped.
        if let leg = editingTransaction ?? duplicatingTransaction,
           let linkedID = leg.linkedTransactionID,
           let partner = transactionStore.transactions.first(where: { $0.id == linkedID }) {
            if editingTransaction != nil { linkedTransaction = partner }
            type = .transfer
            if leg.type == .outflow {
                accountID = leg.accountID
                transferTargetAccountID = partner.accountID
            } else {
                accountID = partner.accountID
                transferTargetAccountID = leg.accountID
            }
        }
        // A category whose type was changed after this transaction was
        // recorded (or that was deleted) isn't offered under this type, so
        // ask for a new one rather than keep it.
        if let edit = editingTransaction, edit.linkedTransactionID == nil, !hasUsableCategory(edit) {
            categoryID = nil
        }
        // A template or duplicate may carry selections that are no longer
        // allowed (e.g. the account has since become a Goal, or was
        // archived). Clear them, then pre-select the last-used account.
        if editingTransaction == nil {
            clearInvalidSelections()
            applyDefaultAccountIfNeeded()
        }
        if movesToGoal {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                showTransferTargetPicker = true
            }
        }
    }
}
