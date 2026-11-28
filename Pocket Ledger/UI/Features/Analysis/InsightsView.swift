//
//  InsightsView.swift
//  Pocket Ledger
//
//  "Behavioural, not analytical": the page answers "am I on track?" before
//  anything else — where the period's money went across the Four Pillars,
//  compared like-for-like with the previous period, and how far the numbers
//  can be trusted. Every figure opens to the transactions behind it.
//

import SwiftUI

struct InsightsView: View {
    @EnvironmentObject var accountStore: AccountStore
    @EnvironmentObject var transactionStore: TransactionStore
    @StateObject var viewModel = InsightsViewModel()

    @State var showingFilterSheet = false
    @State var showingPresetPicker = false
    @State var showingReconcile = false
    @AppStorage("currencySymbol") var currencySymbol: String = "$"
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @Environment(\.scenePhase) var scenePhase
    @AppStorage("fiscalStartDay") var fiscalStartDay: Int = 1

    var result: InsightsResult { viewModel.result }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    VStack(spacing: 4) {
                        pickerSection
                        periodNavigator
                    }

                    if isFilterActive {
                        activeViewBanner
                    }

                    if result.trust.hasConcerns {
                        trustCard
                    }

                    if horizontalSizeClass == .regular {
                        // Wide screens (iPad, an unfolded iPhone Duo): the
                        // summary and trend sit beside the breakdown instead
                        // of stretching across the whole width.
                        HStack(alignment: .top, spacing: 16) {
                            VStack(spacing: 16) {
                                flowsCard
                                trendSection
                            }
                            .frame(maxWidth: .infinity)
                            VStack(spacing: 16) {
                                breakdownSection
                                remarkLookupSection
                            }
                            .frame(maxWidth: .infinity)
                        }
                    } else {
                        flowsCard

                        trendSection

                        breakdownSection

                        remarkLookupSection
                    }
                }
                .padding(.bottom, 32)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Insights")
            .toolbar {
                ToolbarItem(placement: .primaryAction) { filterMenu }
            }
            .onAppear {
                if !availableBreakdownModes.contains(viewModel.breakdownMode) {
                    viewModel.breakdownMode = .category
                }
                recalculate()
            }
            .onChange(of: viewModel.timeRange) { _, _ in
                viewModel.periodOffset = 0   // Reset to current period on range change
                recalculate()
            }
            .onChange(of: viewModel.periodOffset)        { _, _ in recalculate() }
            .onChange(of: viewModel.breakdownMode)       { _, _ in recalculate() }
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
            .onChange(of: viewModel.lookupTerm)          { _, _ in viewModel.refreshLookup() }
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
        }
    }

    // MARK: - Header

    var pickerSection: some View {
        Picker("Range", selection: $viewModel.timeRange) {
            ForEach(TimeRange.allCases, id: \.self) { range in
                Text(range.rawValue).tag(range)
            }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal)
        .padding(.top, 8)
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
