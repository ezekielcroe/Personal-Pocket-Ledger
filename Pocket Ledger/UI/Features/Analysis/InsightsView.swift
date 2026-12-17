//
//  InsightsView.swift
//  Pocket Ledger
//
//  Pattern 9, Analytics / Reporting (Analytical). The page leads with what
//  changed, then explains where the money went, then lets you explore.
//
//  Controls that change which data is shown (period, Spending/Income,
//  filters, saved views) sit in the control row and scope every card.
//  Controls that change how one card draws the same data (the breakdown
//  dimension, the trend's flow) sit in that card. Every figure opens to
//  the transactions behind it.
//

import SwiftUI

struct InsightsView: View {
    @EnvironmentObject var accountStore: AccountStore
    @EnvironmentObject var transactionStore: TransactionStore
    @StateObject var viewModel = InsightsViewModel()

    @State var showingFilterSheet = false
    @State var showingPresetPicker = false
    @State var showingReconcile = false
    /// "Move to a Goal": the amount the transfer form opens with.
    @State var goalTransfer: GoalTransfer?
    /// Where a chart tap leads.
    @State var openedItem: OpenedItem?
    @State var openedDay: Date?
    @State var trendSelection: Date?
    @State var breakdownSearch = ""
    @AppStorage("currencySymbol") var currencySymbol: String = "$"
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @Environment(\.scenePhase) var scenePhase
    @AppStorage("fiscalStartDay") var fiscalStartDay: Int = 1

    var result: InsightsResult { viewModel.result }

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
            .sheet(item: $goalTransfer) { transfer in
                AddTransactionView(goalTransferAmount: transfer.amount)
            }
        }
    }

    // MARK: - Layouts

    /// Phone: one column, in reading order.
    @ViewBuilder
    var compactLayout: some View {
        whatChangedCard
        whereItWentCard
        if result.pace != nil { paceCard }
        trendCard
        breakdownCard
        billsCard
    }

    /// iPad and an unfolded Duo: what changed and where it went beside the
    /// pace, trend and calendar; breakdown and bills side by side below.
    var regularLayout: some View {
        VStack(spacing: 16) {
            HStack(alignment: .top, spacing: 0) {
                VStack(spacing: 16) {
                    whatChangedCard
                    whereItWentCard
                }
                .frame(maxWidth: .infinity)
                VStack(spacing: 16) {
                    if result.pace != nil { paceCard }
                    trendCard
                    heatmapCard
                }
                .frame(maxWidth: .infinity)
            }
            HStack(alignment: .top, spacing: 0) {
                breakdownCard.frame(maxWidth: .infinity)
                billsCard.frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: - Control Row

    /// Period, its navigator and Spending/Income. Filters and saved views
    /// sit in the toolbar. Any change here updates every card.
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

            Picker("View", selection: $viewModel.showsSpending) {
                Text("Spending").tag(true)
                Text("Income").tag(false)
            }
            .pickerStyle(.segmented)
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
