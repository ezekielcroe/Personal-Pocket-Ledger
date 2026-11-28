import SwiftUI

// MARK: - Help View (Table of Contents)

struct HelpView: View {
    /// When true, a "Get Started" button is shown in the toolbar.
    /// This is used on first launch to mark the guide as seen.
    var isOnboarding: Bool = false
    
    @AppStorage("hasSeenOnboarding") private var hasSeenOnboarding: Bool = false
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            List {
                // MARK: - Onboarding Prompt
                if isOnboarding {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Welcome to Pocket Ledger")
                                .font(.title2)
                                .fontWeight(.semibold)
                            Text("Read through this guide to understand the system, then tap Get Started when you're ready.")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                        .padding(.vertical, 6)
                        .listRowBackground(Color.clear)
                    }
                }
                
                // MARK: - 0. Getting Started (first-time only — moved to top)
                Section(header: Text("New Here?")) {
                    NavigationLink(destination: GettingStartedView()) {
                        ManualRow(
                            icon: "map.fill",
                            color: .accentColor,
                            title: "Getting Started",
                            subtitle: "Your first 10 minutes with the app."
                        )
                    }
                }
                
                // MARK: - 1. Introduction
                Section {
                    NavigationLink(destination: ManifestoView()) {
                        ManualRow(
                            icon: "sparkles",
                            color: .accentColor,
                            title: "The Philosophy",
                            subtitle: "Minding your Money."
                        )
                    }
                }
                
                // MARK: - 2. The Core System
                Section(header: Text("The System")) {
                    NavigationLink(destination: AccountsGuideView()) {
                        ManualRow(
                            icon: "building.columns.fill",
                            color: .accentColor,
                            title: "The Four Pillars",
                            subtitle: "Debit, Goal, Limit, and Debt."
                        )
                    }
                    
                    NavigationLink(destination: TaxonomyGuideView()) {
                        ManualRow(
                            icon: "text.alignleft",
                            color: .accentColor,
                            title: "Taxonomy",
                            subtitle: "Categories, Remarks, and the Orthogonal Strategy."
                        )
                    }
                    
                    NavigationLink(destination: InsightsGuideView()) {
                        ManualRow(
                            icon: "chart.bar.fill",
                            color: .accentColor,
                            title: "Insights",
                            subtitle: "Breakdowns, Buckets, and the Remark Lookup."
                        )
                    }
                    
                    NavigationLink(destination: ReconciliationGuideView()) {
                        ManualRow(
                            icon: "checkmark.seal.fill",
                            color: .accentColor,
                            title: "Reconciliation",
                            subtitle: "How fresh each balance is, and the plug."
                        )
                    }
                }
                
                // MARK: - 3. Interaction & Workflow
                Section(header: Text("Interaction")) {
                    NavigationLink(destination: InterfaceGuideView()) {
                        ManualRow(
                            icon: "hand.tap.fill",
                            color: .accentColor,
                            title: "Interface Ergonomics",
                            subtitle: "Thumb-first design and gestures."
                        )
                    }
                    
                    NavigationLink(destination: PowerUserGuideView()) {
                        ManualRow(
                            icon: "keyboard.fill",
                            color: .primary,
                            title: "Power User Features",
                            subtitle: "Templates, reminders & keyboard shortcuts."
                        )
                    }
                }
                
                // MARK: - Footer
                Section {
                    HStack {
                        Spacer()
                        VStack(spacing: 4) {
                            Text("Pocket Ledger")
                                .font(.headline)
                            Text("Field Guide v2.0")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                    }
                    .listRowBackground(Color.clear)
                }
            }
            .navigationTitle("User Manual")
            .toolbar {
                if isOnboarding {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Get Started") {
                            hasSeenOnboarding = true
                            dismiss()
                        }
                        .fontWeight(.semibold)
                        .foregroundStyle(.tint)
                    }
                }
            }
        }
    }
}


struct HelpView_Previews: PreviewProvider {
    static var previews: some View {
        HelpView()
        HelpView(isOnboarding: true)
    }
}
