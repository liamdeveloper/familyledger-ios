import LedgerCore
import SwiftUI

/// Sets the budget of a category from a month on. Shown in a sheet inside a `NavigationStack`.
struct BudgetEditorView: View {
    @State private var model: BudgetEditorModel
    @State private var isChoosingCategory = false
    @State private var saveFailed = false
    @FocusState private var isEditingLimit: Bool
    @Environment(\.dismiss) private var dismiss
    private let calendar: Calendar

    init(model: BudgetEditorModel, calendar: Calendar) {
        _model = State(initialValue: model)
        self.calendar = calendar
    }

    var body: some View {
        Form {
            Section { categoryRow }
                .listRowBackground(Theme.card)
            Section {
                TextField(text: $model.limitText) {
                    Text(verbatim: "0")
                }
                .amountKeyboard(allowsNegative: false)
                .focused($isEditingLimit)
                .accessibilityLabel(Text("Monthly Limit", bundle: .module))
            } header: {
                Text("Monthly Limit", bundle: .module)
            } footer: {
                VStack(alignment: .leading, spacing: 12) {
                    limitHint
                    period
                }
            }
            .listRowBackground(Theme.card)
        }
        .alert(Text("Couldn't Save the Change", bundle: .module), isPresented: $saveFailed) {}
        // The number pad has no return key.
        .ledgerForm(canSave: model.canSave, dismissKeyboard: isEditingLimit ? { isEditingLimit = false } : nil) {
            if model.save() { dismiss() } else { saveFailed = true }
        }
        .navigationTitle(Text("New Budget", bundle: .module))
        .inlineNavigationTitle()
        .toolbar {
            CancelToolbarItem { dismiss() }
        }
        .navigationDestination(isPresented: $isChoosingCategory) {
            CategoryPicker(
                groups: model.categoryGroups, unavailable: model.unavailableCategories, selection: $model.categoryId
            )
        }
    }

    private var categoryRow: some View {
        Button {
            // A field left focused gets the keyboard back on return.
            isEditingLimit = false
            isChoosingCategory = true
        } label: {
            HStack {
                FormRowLabel(
                    symbol: model.selectedCategory.map { IconCode.symbolName(for: $0.icon) } ?? "square.grid.2x2",
                    colorHex: model.selectedCategory?.colorHex ?? "#8E8E93",
                    title: model.selectedParent.map { Text(verbatim: $0.name) } ?? Text("Category", bundle: .module),
                    value: model.selectedCategory.map { Text(verbatim: $0.name) } ?? Text("Choose", bundle: .module)
                )
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.inkSecondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var limitHint: some View {
        if let limit = model.limit {
            Text(verbatim: limit.formatted())
        } else if !model.limitText.isEmpty {
            Text("Enter a whole number of đồng greater than zero, up to 15 digits.", bundle: .module)
                .foregroundStyle(Theme.negative)
        }
    }

    /// Says which months change, because a later month can have a budget of its own.
    private var period: Text {
        let first = name(of: model.month)
        guard let next = model.nextChange else {
            return Text("Applies from \(first) on, until you change it.", bundle: .module)
        }
        return next.previous == model.month
            ? Text("Applies to \(first) only. What is already set from \(name(of: next)) on stays as it is.", bundle: .module)
            : Text("Applies from \(first) to \(name(of: next.previous)). What is already set from \(name(of: next)) on stays as it is.", bundle: .module)
    }

    private func name(of month: MonthKey) -> String {
        month.firstDay(in: calendar).formatted(.dateTime.month(.wide).year())
    }
}

#Preview {
    NavigationStack {
        BudgetEditorView(
            model: BudgetEditorModel(
                month: MonthKey(date: .now, calendar: .ledger), resolver: BudgetResolver([]),
                categories: HouseholdDefaults.categories(),
                repository: InMemoryBudgetRepository(store: InMemoryLedgerStore())
            ),
            calendar: .ledger
        )
    }
}
