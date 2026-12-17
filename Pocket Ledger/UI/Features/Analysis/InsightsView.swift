//
//  InsightsView.swift
//  Pocket Ledger
//
//  Pattern 9, Analytics / Reporting (Analytical). The page reads as a
//  story: this period's result (Where It Went), whether you're on track
//  (Pace), what stood out (What Changed), then history and detail.
//
//  Controls that change which data is shown (period, filters, saved views)
//  sit in the control row and toolbar and scope every card. Controls that
//  change one card (the breakdown's Spending/Income and dimension) sit in
//  that card. People choose which cards appear in Edit Cards; the order
//  stays fixed.
//

import SwiftUI

struct InsightsView: View {
    @EnvironmentObject var accountStore: AccountStore
    @EnvironmentObject var transactionStore: TransactionStore
    @StateObject var viewModel = InsightsViewModel()

    @State var showingFilterSheet = false
    @State var showingPresetPicker = false
    @State var showingReconcile = false
    @State var showingCardsSheet = false
    @AppStorage(InsightCard.hiddenKey) var hiddenCardsStored = ""
    /// "Move to a Goal": the amount the transfer form opens with.
    @State var goalTransfer: GoalTransfer?
    /// The item a waterfall column opens, and the day a calendar tap opens.
    @State var openedItem: OpenedItem?
    @State var openedDay: Date?
    /// The trend period tapped to reveal its figures.
    @State var trendSelection: Date?
    @State var breakdownSearch = ""
    @AppStorage("currencySymbol") var currencySymbol: String = "$"
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @Environment(\.scenePhase) var scenePhase
    @AppStorage("fiscalStartDay") var fiscalStartDay: Int = 1

    var result: InsightsResult { viewModel.result }

    func shows(_ card: InsightCard) -> Bool {
        !InsightCard.hidden(from: hiddenCardsStored).contains(card)
    }

    struct GoalTransfer: Identifiable {
        let id = UUID()
        let amount: Decimal
    }

    /// An item detail screen opened from a chart (rows use NavigationLink).
    struct OpenedItem: Hashable {
        let key: InsightItemKey
        let title: String
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    controlRow

                    if isFilterActive {
                        activeViewBanner
                    }

                    if result.trust.hasConcerns {
                        trustCard
                    }

                    Group {
                        if horizontalSizeClass == .regular {
                            regularLayout
                        } else {
                            compactLayout
                        }
                    }
                    // Cards keep their last render while a recalculation
                    // runs; they dim only if it takes noticeably long.
                    .opacity(viewModel.isStale ? 0.6 : 1)

                    editCardsFooter
                }
                .padding(.bottom, 32)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Insights")
            .toolbar {
                ToolbarItem(placement: .primaryAction) { filterMenu }
            }
            .navigationDestination(item: $openedItem) { item in
                InsightItemDetailView(key: item.key, title: item.title, insights: viewModel)
            }
            .navigationDestination(item: $openedDay) { day in
                InsightDrillDownView(
                    title: day.formatted(.dateTime.weekday(.wide).day().month(.wide)),
                    subtitle: "Spending",
                    transactions: result.detail.spending.filter { Calendar.current.isDate($0.date, inSameDayAs: day) })
            }
            .onAppear {
                if !availableBreakdownModes.contains(viewModel.breakdownMode) {
                    viewModel.breakdownMode = .category
                }
                recalculate()
            }
            .onChange(of: viewModel.timeRange) { _, _ in
                viewModel.periodOffset = 0   // Reset to current period on range change
                trendSelection = nil
                recalculate()
            }
            .onChange(of: viewModel.periodOffset)        { _, _ in trendSelection = nil; recalculate() }
            .onChange(of: viewModel.breakdownMode)       { _, _ in breakdownSearch = ""; recalculate() }
            .onChange(of: viewModel.showsSpending)       { _, _ in recalculate() }
            .onChange(of: viewModel.filters)             { _, _ in recalculate() }
            .onChange(of: transactionStore.transactions) { _, _ in recalculate() }
            .onChange(of: transactionStore.remarkBuckets) { _, _ in recalculate() }
            // Reconciling changes verification dates (the trust card).
            .onChange(of: accountStore.accounts)         { _, _ in recalculate() }
            .onChange(of: accountStore.accountGroups)    { _, _ in recalculate() }
            .onChange(of: transactionStore.categories)   { _, _ in recalculate() }
            .onChange(of: fiscalStartDay)                { _, _ in recalculate() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { recalculate() }
            }
            .sheet(isPresented: $showingFilterSheet) {
                FilterSheet(
                    filters: $viewModel.filters,
                    selectedPresetID: $viewModel.selectedPresetID,
                    breakdownMode: viewModel.breakdownMode,
                    showsSpending: viewModel.showsSpending
                )
            }
            .sheet(isPresented: $showingPresetPicker) {
                PresetPickerSheet(
                    selectedPresetID: $viewModel.selectedPresetID,
                    onSelect: { viewModel.apply($0) },
                    onReset: { viewModel.resetFilters() }
                )
            }
            .sheet(isPresented: $showingReconcile) {
                NavigationStack {
                    ReconcileSessionView()
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Close") { showingReconcile = false }
                            }
                        }
                }
            }
            .sheet(isPresented: $showingCardsSheet) {
                InsightCardsSheet()
            }
            .sheet(item: $goalTransfer) { transfer in
                AddTransactionView(goalTransferAmount: transfer.amount)
            }
        }
    }

    // MARK: - Layouts

    /// Phone: one column, in story order.
    @ViewBuilder
    var compactLayout: some View {
        if shows(.whereItWent) { whereItWentCard }
        if shows(.pace), result.pace != nil { paceCard }
        if shows(.whatChanged) { whatChangedCard }
        if shows(.trend) { trendCard }
        if shows(.calendar) { heatmapCard }
        if shows(.breakdown) { breakdownCard }
        if shows(.bills) { billsCard }
    }

    /// iPad and an unfolded Duo: this period (result, pace, what changed)
    /// beside its history (trend, calendar); breakdown and bills below.
    var regularLayout: some View {
        VStack(spacing: 16) {
            HStack(alignment: .top, spacing: 0) {
                VStack(spacing: 16) {
                    if shows(.whereItWent) { whereItWentCard }
                    if shows(.pace), result.pace != nil { paceCard }
                    if shows(.whatChanged) { whatChangedCard }
                }
                .frame(maxWidth: .infinity)
                VStack(spacing: 16) {
                    if shows(.trend) { trendCard }
                    if shows(.calendar) { heatmapCard }
                }
                .frame(maxWidth: .infinity)
            }
            HStack(alignment: .top, spacing: 0) {
                if shows(.breakdown) { breakdownCard.frame(maxWidth: .infinity) }
                if shows(.bills) { billsCard.frame(maxWidth: .infinity) }
            }
        }
    }

    /// Under the last card, or alone when every card is hidden.
    var editCardsFooter: some View {
        let allHidden = InsightCard.hidden(from: hiddenCardsStored).count == InsightCard.allCases.count
        return VStack(spacing: 8) {
            if allHidden {
                Text("All cards are hidden.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            Button {
                showingCardsSheet = true
            } label: {
                Label("Edit Cards", systemImage: "slider.horizontal.3")
                    .frame(minHeight: 44)
            }
        }
        .padding(.top, allHidden ? 24 : 0)
    }

    // MARK: - Control Row

    /// Period and its navigator. Filters and saved views sit in the
    /// toolbar. Any change here updates every card.
    var controlRow: some View {
        VStack(spacing: 4) {
            Picker("Range", selection: $viewModel.timeRange) {
                ForEach(TimeRange.allCases, id: \.self) { range in
                    Text(range.rawValue).tag(range)
                }
            }
            .pickerStyle(.segmented)
            .padding(.top, 8)

            periodNavigator
        }
        .padding(.horizontal)
    }

    /// The current period with back/forward chevrons. Tap the label to jump
    /// back to the current period. "All Time" shows a plain label.
    var periodNavigator: some View {
        Group {
            if viewModel.supportsNavigation {
                HStack(spacing: 16) {
                    Button {
                        viewModel.goBack()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.tint)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Previous \(viewModel.periodNoun)")

                    Button {
                        viewModel.returnToCurrentPeriod()
                    } label: {
                        Text(periodLabel)
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .foregroundColor(viewModel.periodOffset == 0 ? .secondary : .primary)
                    }
                    .buttonStyle(.plain)
                    .animation(nil, value: viewModel.periodOffset)
                    .accessibilityHint(viewModel.periodOffset == 0 ? "" : "Returns to the current \(viewModel.periodNoun)")

                    Button {
                        viewModel.goForward()
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.tint)
                            .opacity(viewModel.canGoForward ? 1 : 0)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .disabled(!viewModel.canGoForward)
                    .accessibilityLabel("Next \(viewModel.periodNoun)")
                }
            } else {
                Text(periodLabel)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundColor(.secondary)
                    .frame(minHeight: 44)
                    .animation(nil, value: viewModel.timeRange)
            }
        }
    }

    var periodLabel: String {
        viewModel.timeRange == .allTime ? "All time" : Formatters.formatInterval(viewModel.currentDateInterval)
    }

    var filterMenu: some View {
        Menu {
            Button { showingFilterSheet = true } label: {
                Label("Filter", systemImage: "line.3.horizontal.decrease.circle")
            }
            Button { showingPresetPicker = true } label: {
                Label("Saved Views", systemImage: "bookmark")
            }
            Divider()
            Button { showingCardsSheet = true } label: {
                Label("Edit Cards", systemImage: "slider.horizontal.3")
            }
        } label: {
            Image(systemName: isFilterActive
                  ? "line.3.horizontal.decrease.circle.fill"
                  : "line.3.horizontal.decrease.circle")
        }
        .accessibilityLabel(isFilterActive ? "Filters, active" : "Filters and saved views")
    }

    var activeViewBanner: some View {
        HStack {
            Image(systemName: viewModel.selectedPresetID != nil
                  ? "bookmark.fill"
                  : "line.3.horizontal.decrease.circle.fill")
            Text(
                viewModel.selectedPresetID != nil
                ? (transactionStore.insightPresets.first(where: { $0.id == viewModel.selectedPresetID })?.name ?? "View")
                : "Custom Filter"
            )
            .fontWeight(.medium)
            Spacer()
            Button("Edit") { showingFilterSheet = true }
            Button("Clear") { viewModel.resetFilters() }
        }
        .font(.subheadline)
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08))
        }
        .padding(.horizontal)
    }

    // MARK: - Logic Helpers

    var isFilterActive: Bool {
        !viewModel.filters.isEmpty
    }

    func recalculate() {
        // "This month" means the month it is now, even if the app has been
        // open since before midnight.
        viewModel.selectedAnchorDate = Date()
        viewModel.calculate(accountStore: accountStore, transactionStore: transactionStore)
    }
}
