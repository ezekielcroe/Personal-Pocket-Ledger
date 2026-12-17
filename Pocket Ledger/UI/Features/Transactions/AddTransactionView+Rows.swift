//
//  AddTransactionView+Rows.swift
//  Pocket Ledger
//
//  Add Transaction: the header, the account and date row, category chips,
//  the detail fields, and the "…" menu.
//

import SwiftUI

extension AddTransactionView {

    // MARK: - Header

    /// Type (new transactions only) and amount, without section chrome.
    var headerSection: some View {
        Section {
            VStack(spacing: 12) {
                if editingTransaction == nil && !isSettled {
                    Picker("Type", selection: $type) {
                        ForEach(TransactionType.allCases) { t in
                            Text(t.rawValue.capitalized).tag(t)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                VStack(spacing: 4) {
                    TextField("0.00", text: $amountString)
                        .keyboardType(.decimalPad)
                        .font(.heroAmount)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(MoneyDirection(type).color)
                        .focused($focusedField, equals: .amount)
                        .accessibilityLabel("Amount")
                        // Hardware keyboards; the on-screen pad uses "Next".
                        .onSubmit { moveToNextField(from: .amount) }

                    // Live result while a calculation is being typed.
                    if let preview = amountPreview {
                        Text(preview.text)
                            .font(.subheadline.monospacedDigit())
                            .foregroundColor(.secondary)
                            .transition(.opacity)
                    }
                    if isOutlier {
                        Label("Flagged as a one-off", systemImage: "flag")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .id(Field.amount)
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
    }

    // MARK: - Account and Date

    /// Account on the left opens the picker; the date on the right is a
    /// menu. Transfers add a second row for the To account.
    var accountAndDateSection: some View {
        Section {
            if editingTransaction != nil, linkedTransaction != nil {
                Label("Linked Transfer", systemImage: "link")
                    .foregroundColor(.secondary)
            }

            HStack(spacing: 12) {
                if isSettled {
                    settledAccountLabel
                } else {
                    accountButton(label: type == .transfer ? "From" : "Account",
                                  value: accountName(for: accountID)) {
                        showAccountPicker = true
                    }
                }
                Divider()
                dateMenu
            }

            if type == .transfer {
                accountButton(label: "To", value: accountName(for: transferTargetAccountID)) {
                    showTransferTargetPicker = true
                }
            }
        }
    }

    /// The account chosen in the Add tab, shown but not changeable here:
    /// to use another, close the form and pick it there.
    var settledAccountLabel: some View {
        let account = accountStore.accounts.first { $0.id == accountID }
        return HStack(spacing: 10) {
            if let account {
                AccountTypeIcon(type: account.accountType, size: 24)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(type == .inflow ? "Into" : "From")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text(account?.name ?? "")
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    func accountButton(label: String, value: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(label)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(value ?? "Choose")
                        .foregroundColor(value == nil ? .accentColor : .primary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label): \(value ?? "not chosen")")
    }

    var dateMenu: some View {
        Menu {
            Button("Today") { date = Date() }
            Button("Yesterday") {
                date = Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()
            }
            Button("Pick a Date…") { showDatePicker = true }
        } label: {
            VStack(alignment: .trailing, spacing: 2) {
                Text("Date")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text(dateLabel)
                    .foregroundColor(.primary)
                    .lineLimit(1)
            }
            .frame(minWidth: 88, minHeight: 44, alignment: .trailing)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Date: \(dateLabel)")
    }

    var dateLabel: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        let sameYear = calendar.isDate(date, equalTo: Date(), toGranularity: .year)
        return sameYear
            ? date.formatted(.dateTime.day().month(.abbreviated))
            : date.formatted(.dateTime.day().month(.abbreviated).year())
    }

    var datePickerSheet: some View {
        NavigationStack {
            DatePicker("Date", selection: $date, displayedComponents: [.date])
                .datePickerStyle(.graphical)
                .padding(.horizontal)
                .navigationTitle("Pick a Date")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showDatePicker = false }
                    }
                }
            Spacer(minLength: 0)
        }
        .presentationDetents([.medium, .large])
    }

    // MARK: - Category

    /// Common categories as one-tap chips, with the full list behind "More".
    var categorySection: some View {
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
                            CategoryChip(category: category, isSelected: category.id == categoryID) {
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

    // MARK: - Details

    /// Fields switched on in Settings, plus any hidden one that already
    /// held a value when the form opened, so no data is hidden unseen.
    var visibleDetailFields: [Field] {
        let source = editingTransaction ?? duplicatingTransaction
        var initiallyFilled = Set<Field>()
        if source?.who.isEmpty == false || template?.who.isEmpty == false { initiallyFilled.insert(.who) }
        if source?.place.isEmpty == false || template?.place.isEmpty == false { initiallyFilled.insert(.place) }
        if source?.tags.isEmpty == false || template?.tags.isEmpty == false { initiallyFilled.insert(.tags) }
        if source?.remark.isEmpty == false || template?.remark.isEmpty == false { initiallyFilled.insert(.note) }

        var fields: [Field] = []
        if settingShowsWho || initiallyFilled.contains(.who) { fields.append(.who) }
        if settingShowsPlace || initiallyFilled.contains(.place) { fields.append(.place) }
        if settingShowsTags || initiallyFilled.contains(.tags) { fields.append(.tags) }
        if settingShowsNote || initiallyFilled.contains(.note) { fields.append(.note) }
        return fields
    }

    var detailsSection: some View {
        Section {
            ForEach(visibleDetailFields, id: \.self) { field in
                detailRow(field)
                    .id(field)
            }
        } header: {
            Text("Details")
        }
    }

    @ViewBuilder
    func detailRow(_ field: Field) -> some View {
        switch field {
        case .who:
            detailField("Who", text: $whoText, prompt: "Person or business", field: .who)
        case .place:
            detailField("Place", text: $placeText, prompt: "Where", field: .place)
        case .tags:
            detailField("Tags", text: $tagsText, prompt: "Why, e.g. work, date night", field: .tags)
        case .note:
            detailField("Note", text: $remark, prompt: "Anything else", field: .note)
        case .amount:
            EmptyView()
        }
    }

    /// A visible label beside the field; the prompt only hints at the format.
    func detailField(_ label: String, text: Binding<String>, prompt: String, field: Field) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .frame(minWidth: 52, alignment: .leading)
                .accessibilityHidden(true)
            TextField(label, text: text, prompt: Text(prompt), axis: field == .note ? .vertical : .horizontal)
                .focused($focusedField, equals: field)
                .submitLabel(nextField(after: field) == nil ? .done : .next)
                .autocorrectionDisabled(field != .note)
                .textInputAutocapitalization(field == .tags ? .never : .sentences)
                .lineLimit(field == .note ? 1...4 : 1...1)
                .onSubmit { moveToNextField(from: field) }
                .onKeyPress(.tab) {
                    // Hardware keyboards: Tab takes the top suggestion.
                    guard let top = fieldSuggestions.first(where: \.canAutoAccept) else { return .ignored }
                    apply(top)
                    return .handled
                }
                .accessibilityLabel(label)
        }
    }

    // MARK: - "…" Menu

    /// Options people rarely need, out of the form itself. A trial: if the
    /// one-off flag is missed, it comes back as a row.
    var optionsMenu: some View {
        Menu {
            Toggle(isOn: $isOutlier) {
                Label("Flag as One-off", systemImage: "flag")
            }
            if editingTransaction == nil {
                // A template always starts from an account.
                Button {
                    templateName = suggestedTemplateName
                    isShowingTemplateSheet = true
                } label: {
                    Label(accountID == nil ? "Save as Template (choose an account first)" : "Save as Template",
                          systemImage: "square.and.arrow.down")
                }
                .disabled(accountID == nil)
            }
            Button {
                showFieldSettings = true
            } label: {
                Label("Choose Fields…", systemImage: "list.bullet.rectangle")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel("More options")
    }

    // MARK: - Row Builders

    func pickerRow(label: String, value: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(label)
                Spacer()
                Text(value ?? "Choose")
                    .foregroundColor(.secondary)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .foregroundColor(.primary)
    }

    func operatorButton(_ systemImage: String, insert symbol: String, label: String) -> some View {
        Button {
            amountString.append(symbol)
        } label: {
            Image(systemName: systemImage)
        }
        .accessibilityLabel(label)
    }

    // MARK: - Amount Preview

    /// "= $22.50" while the amount contains a calculation; nil for a plain
    /// number. A leading minus alone doesn't count as a calculation.
    var amountPreview: (text: String, isValid: Bool)? {
        let trimmed = amountString.trimmingCharacters(in: .whitespaces)
        let operators: Set<Character> = ["+", "-", "*", "/", "×", "÷"]
        guard trimmed.dropFirst().contains(where: { operators.contains($0) }) else { return nil }
        if let value = MathParser.evaluate(trimmed) {
            return ("= " + value.formattedCurrency(symbol: currencySymbol), true)
        }
        return ("Not a valid calculation", false)
    }

    static func plainAmount(_ amount: Decimal) -> String {
        Formatters.plainAmount(amount)
    }

    // MARK: - Category Chips

    /// Up to five categories for the current type, most used first. The
    /// selected category is always shown, even if it isn't a frequent one.
    var categoryChips: [Category] {
        guard let categoryType = CategoryType(rawValue: type.rawValue) else { return [] }
        var chips = transactionStore.suggestedCategories(for: categoryType, limit: 5)
        if let id = categoryID,
           !chips.contains(where: { $0.id == id }),
           let selected = transactionStore.categories.first(where: { $0.id == id }) {
            chips = [selected] + chips.prefix(4)
        }
        return chips
    }

    /// "More" appears only when some categories aren't already chips.
    func showsMoreCategoriesChip(besides chips: [Category]) -> Bool {
        guard let categoryType = CategoryType(rawValue: type.rawValue) else { return false }
        let shown = chips.filter { !$0.isSystemCategory && !$0.isArchived }.count
        return transactionStore.selectableCategoryCount(for: categoryType) > shown
    }

    func selectCategory(_ id: UUID) {
        categoryID = id
        Haptics.selectionChanged()
        // Move on to the first empty detail field.
        if let first = firstEmptyDetailField {
            focusedField = first
        }
    }
}
