import SwiftUI

struct EditCategoryView: View {
    @EnvironmentObject var transactionStore: TransactionStore
    @Environment(\.dismiss) var dismiss
    var category: Category
    
    @State private var name: String
    @State private var emoji: String
    @State private var type: CategoryType

    init(category: Category) {
        self.category = category
        _name = State(initialValue: category.name)
        _emoji = State(initialValue: category.emoji)
        _type = State(initialValue: category.type)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("Details")) {
                    LabeledContent("Name") {
                        TextField("e.g. Groceries", text: $name)
                            .multilineTextAlignment(.trailing)
                            .submitLabel(.next)
                    }
                    LabeledContent("Emoji (Optional)") {
                        TextField("e.g. 🛒", text: $emoji)
                            .multilineTextAlignment(.trailing)
                            .submitLabel(.done)
                    }
                }
                
                Section(header: Text("Type"),
                        footer: type == category.type ? nil : Text("Transactions already in this category keep it. If you edit one whose type no longer matches, you'll be asked to choose a new category.")) {
                    Picker("Type", selection: $type) {
                        ForEach(CategoryType.allCases) { t in
                            Text(t.rawValue.capitalized).tag(t)
                        }
                    }
                    .pickerStyle(SegmentedPickerStyle())
                }
            }
            .formToolbar(
                title: "Edit Category",
                canSave: !name.trimmingCharacters(in: .whitespaces).isEmpty,
                onSave: {
                    transactionStore.updateCategory(id: category.id, name: name, type: type, emoji: emoji)
                    dismiss()
                },
                onCancel: {
                    dismiss()
                },
                disabledReason: "Enter a category name"
            )
        }
    }
}
