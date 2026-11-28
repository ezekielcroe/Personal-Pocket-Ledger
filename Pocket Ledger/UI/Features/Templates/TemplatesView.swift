import SwiftUI

struct TemplatesView: View {
    @EnvironmentObject var accountStore: AccountStore
    @EnvironmentObject var transactionStore: TransactionStore
    
    // Controls presentation of the template usage sheet
    @State private var selectedTemplate: TransactionTemplate?
    
    // Controls presentation of the Edit sheet
    @State private var templateToEdit: TransactionTemplate?
    @State private var templateToDelete: TransactionTemplate?

    // MARK: - Search State
    @State private var searchText = ""
    
    // MARK: - Expansion State
    @State private var isScheduledExpanded = true
    @State private var isStandardExpanded = true

    // MARK: - Filter & Sort Logic
    var filteredTemplates: [TransactionTemplate] {
        // 1. Determine which list to start with
        let templatesToFilter: [TransactionTemplate]
        
        if searchText.isEmpty {
            templatesToFilter = transactionStore.templates
        } else {
            templatesToFilter = transactionStore.templates.filter { template in
                let nameMatch = template.name.localizedCaseInsensitiveContains(searchText)
                let accName = accountName(for: template.accountID) ?? ""
                let accMatch = accName.localizedCaseInsensitiveContains(searchText)
                let catName = categoryName(for: template.categoryID) ?? ""
                let catMatch = catName.localizedCaseInsensitiveContains(searchText)
                return nameMatch || accMatch || catMatch
            }
        }
        
        // 2. Sort the resulting list Alphabetically
        return templatesToFilter.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }
    
    // Split into groups
    var scheduledTemplates: [TransactionTemplate] {
        filteredTemplates.filter { $0.reminderSchedule != nil }
    }
    
    var standardTemplates: [TransactionTemplate] {
        filteredTemplates.filter { $0.reminderSchedule == nil }
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Custom Search Bar
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.secondary)
                    TextField("Search templates...", text: $searchText)
                }
                .padding(10)
                .background(Color(UIColor.secondarySystemBackground))
                .cornerRadius(10)
                .padding(.horizontal)
                .padding(.bottom, 10)

                List {
                    if transactionStore.templates.isEmpty {
                        Text("No templates yet. Create one from the Add Transaction form.")
                            .foregroundColor(.secondary)
                            .padding()
                    } else if filteredTemplates.isEmpty {
                        Text("No templates match your search.")
                            .foregroundColor(.secondary)
                            .padding()
                    } else {
                        // SECTION 1: STANDARD
                        if !standardTemplates.isEmpty {
                            DisclosureGroup(
                                isExpanded: $isStandardExpanded,
                                content: {
                                    ForEach(standardTemplates) { template in
                                        templateRow(template)
                                    }
                                },
                                label: { headerLabel(title: "Standard", count: standardTemplates.count, icon: "list.bullet", color: .primary) }
                            )
                        }
                        
                        // SECTION 2: WITH REMINDERS
                        if !scheduledTemplates.isEmpty {
                            DisclosureGroup(
                                isExpanded: $isScheduledExpanded,
                                content: {
                                    ForEach(scheduledTemplates) { template in
                                        templateRow(template)
                                    }
                                },
                                label: { headerLabel(title: "Scheduled", count: scheduledTemplates.count, icon: "bell.fill", color: .blue) }
                            )
                        }
                    }
                }
                .listStyle(.plain) // Cleaner look with custom search bar
            }
            // Keep rows a readable width on an iPad or unfolded iPhone Duo.
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
            .navigationTitle("Templates")
            
            // Sheets
            .sheet(item: $selectedTemplate) { template in
                AddTransactionView(initialType: template.type, template: template)
                    .environmentObject(transactionStore)
            }
            .sheet(item: $templateToEdit) { template in
                EditTemplateView(template: template)
                    .environmentObject(transactionStore)
            }
            .confirmingDeletion(of: $templateToDelete) { template in
                "Delete “\(template.name)”?"
            } message: { template in
                template.reminderSchedule == nil
                    ? "Transactions you recorded from it aren't affected."
                    : "Its reminder stops too. Transactions you recorded from it aren't affected."
            } delete: { template in
                transactionStore.removeTemplate(template)
            }
        }
    }
    
    // MARK: - View Builders
    
    private func headerLabel(title: String, count: Int, icon: String, color: Color) -> some View {
        HStack {
            Label(title, systemImage: icon)
                .font(.headline)
                .foregroundColor(color)
            Spacer()
            Text("\(count)")
                .font(.caption)
                .foregroundColor(.secondary)
                .padding(.horizontal, 8)
                .background(Color(.secondarySystemBackground))
                .clipShape(Capsule())
        }
        .padding(.vertical, 4)
    }
    
    @ViewBuilder
    private func templateRow(_ template: TransactionTemplate) -> some View {
        HStack {
            // 1. The Main Template Info (Tap to use)
            Button {
                selectedTemplate = template
            } label: {
                VStack(alignment: .leading) {
                    Text(template.name)
                        .foregroundColor(.primary)
                    HStack {
                        Text(template.type.rawValue.capitalized)
                        if let accountName = accountName(for: template.accountID) {
                            Text("– \(accountName)")
                        }
                        if let categoryName = categoryName(for: template.categoryID) {
                            Text("– \(categoryName)")
                        }
                    }
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    
                    // Reminder Detail
                    if let schedule = template.reminderSchedule {
                        HStack(spacing: 4) {
                            Image(systemName: "bell.fill")
                                .font(.caption2)
                            Text(schedule.summary)
                                .font(.caption2)
                        }
                        .foregroundColor(.blue)
                        .padding(.top, 2)
                    }
                }
            }
            
            Spacer()
            
            // 2. Visible Edit Button
            Button {
                templateToEdit = template
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .foregroundColor(.secondary)
                    .padding(.leading, 10)
            }
            .buttonStyle(.borderless)
        }
        // Swipe Actions
        .swipeActions(edge: .leading) {
            Button {
                templateToEdit = template
            } label: {
                Label("Edit", systemImage: "pencil")
            }
            .tint(.blue)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                templateToDelete = template
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }
    
    // MARK: - Helpers
    
    private func accountName(for id: UUID?) -> String? {
        guard let id = id else { return nil }
        return accountStore.accounts.first(where: { $0.id == id })?.name
    }

    private func categoryName(for id: UUID?) -> String? {
        guard let id = id else { return nil }
        return transactionStore.categories.first(where: { $0.id == id })?.name
    }
}
