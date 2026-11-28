import SwiftUI

struct ManageCategoriesView: View {
    @EnvironmentObject var transactionStore: TransactionStore
    @State private var showingAddSheet = false
    @State private var categoryToEdit: Category?
    @State private var categoryToDelete: Category?
    @State private var searchText = ""
    @State private var isArchivedExpanded = false
    
    // MARK: - Filtering Logic
    
    private func filterAndSort(_ categories: [Category]) -> [Category] {
        let filtered: [Category]
        if searchText.isEmpty {
            filtered = categories
        } else {
            filtered = categories.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
        }
        return filtered.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    
    /// The user's own categories. The app's system categories (Transfer,
    /// Reconciliation Adjustment) are managed by the app and not listed.
    private var userCategories: [Category] {
        transactionStore.categories.filter { !$0.isSystemCategory }
    }
    
    var activeInflow: [Category] {
        filterAndSort(userCategories.filter { $0.type == .inflow && !$0.isArchived })
    }
    
    var activeOutflow: [Category] {
        filterAndSort(userCategories.filter { $0.type == .outflow && !$0.isArchived })
    }
    
    var archivedCategories: [Category] {
        filterAndSort(userCategories.filter { $0.isArchived })
    }
    
    var body: some View {
        ZStack {
            List {
                // INFLOW SECTION (Active)
                if !activeInflow.isEmpty {
                    Section(header: Text("Inflow")) {
                        ForEach(activeInflow) { category in
                            categoryRow(category)
                        }
                    }
                }
                
                // OUTFLOW SECTION (Active)
                if !activeOutflow.isEmpty {
                    Section(header: Text("Outflow")) {
                        ForEach(activeOutflow) { category in
                            categoryRow(category)
                        }
                    }
                }
                
                // ARCHIVED SECTION
                if !archivedCategories.isEmpty {
                    DisclosureGroup(isExpanded: $isArchivedExpanded) {
                        ForEach(archivedCategories) { category in
                            categoryRow(category)
                        }
                    } label: {
                        HStack {
                            Image(systemName: "archivebox")
                            Text("Archived Categories")
                            Spacer()
                            Text("\(archivedCategories.count)")
                                .foregroundColor(.secondary)
                                .font(.caption)
                        }
                        .foregroundColor(.secondary)
                    }
                }
                
                // EMPTY STATE
                if activeInflow.isEmpty && activeOutflow.isEmpty && archivedCategories.isEmpty {
                    if searchText.isEmpty {
                        ContentUnavailableView {
                            Label("No Categories Yet", systemImage: "folder")
                        } description: {
                            Text("A few broad categories, such as Food, Housing and Transport, keep your Insights readable.")
                        } actions: {
                            Button("Add Category") { showingAddSheet = true }
                                .buttonStyle(.borderedProminent)
                        }
                    } else {
                        ContentUnavailableView {
                            Label("No Categories Match “\(searchText)”", systemImage: "magnifyingglass")
                        } actions: {
                            Button("Clear Search") { searchText = "" }
                        }
                    }
                }
            }
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always))
            .navigationTitle("Categories")
            .sheet(isPresented: $showingAddSheet) {
                AddCategoryView()
            }
            .sheet(item: $categoryToEdit) { category in
                EditCategoryView(category: category)
            }
            .safeAreaInset(edge: .bottom) {
                BottomActionBar {
                    Button { showingAddSheet = true } label: {
                        Label("Add Category", systemImage: "plus")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .confirmingDeletion(of: $categoryToDelete) { category in
                "Delete “\(category.name)”?"
            } message: { category in
                let count = transactionStore.transactionCount(inCategory: category.id)
                return count == 0
                    ? "No transactions use this category."
                    : "\(count) transaction\(count == 1 ? "" : "s") use\(count == 1 ? "s" : "") this category and will show as Unknown. Archive it instead to keep them filed under it."
            } alternative: { category in
                category.isArchived || transactionStore.transactionCount(inCategory: category.id) == 0 ? nil :
                    DeletionAlternative(label: "Archive Instead") {
                        transactionStore.setCategory(category, archived: true)
                    }
            } delete: { category in
                transactionStore.deleteCategory(category)
            }
        }
    }
    
    // MARK: - Reusable Category Row
    
    @ViewBuilder
    private func categoryRow(_ category: Category) -> some View {
        HStack {
            Text(category.emoji)
                .grayscale(category.isArchived ? 1.0 : 0.0)
                .opacity(category.isArchived ? 0.6 : 1.0)
            
            Text(category.name)
                .foregroundColor(category.isArchived ? .secondary : .primary)
            
            Spacer()
        }
        .contentShape(Rectangle())
        .onTapGesture { categoryToEdit = category }
        .swipeActions(edge: .leading) {
            Button { categoryToEdit = category } label: {
                Label("Edit", systemImage: "pencil")
            }
            .tint(.accentColor)
        }
        .swipeActions(edge: .trailing) {
            // TOGGLE ARCHIVE ACTION
            Button {
                toggleArchive(category)
            } label: {
                if category.isArchived {
                    Label("Unarchive", systemImage: "arrow.uturn.backward")
                } else {
                    Label("Archive", systemImage: "archivebox")
                }
            }
            .tint(.gray)
            
            Button(role: .destructive) { categoryToDelete = category } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }
    
    // MARK: - Actions
    
    private func toggleArchive(_ category: Category) {
        withMotion {
            transactionStore.setCategory(category, archived: !category.isArchived)
        }
    }
}
