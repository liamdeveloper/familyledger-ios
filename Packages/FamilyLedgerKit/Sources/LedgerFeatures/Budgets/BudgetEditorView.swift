import LedgerCore
import SwiftUI

/// Sets, changes or removes the budget of a category from a month on. Shown in a sheet inside a
/// `NavigationStack`.
struct BudgetEditorView: View {
    @State private var model: BudgetEditorModel
    @State private var isChoosingCategory = false
    @State private var isConfirmingRemoval = false
    @State private var saveFailed = false
    @FocusState private var isEditingLimit: Bool
    @Environment(\.dismiss) private var dismiss
    private let calendar: Calendar
    private let onSave: () -> Void

    /// - Parameter onSave: Runs after Save, but not after Remove, just before the form closes.
    init(model: BudgetEditorModel, calendar: Calendar, onSave: @escaping () -> Void = {}) {
        _model = State(initialValue: model)
        self.calendar = calendar
        self.onSave = onSave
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
            if !model.isNew {
                Section { removeButton }
                    .listRowBackground(Theme.card)
            }
        }
        .alert(removalQuestion, isPresented: $isConfirmingRemoval) {
            Button(role: .destructive) {
                close(model.remove())
            } label: {
                Text("Remove", bundle: .module)
            }
            Button(role: .cancel) {} label: {
                Text("Cancel", bundle: .module)
            }
        } message: {
            removalEffect
        }
        .alert(Text("Couldn't Save the Change", bundle: .module), isPresented: $saveFailed) {}
        // The number pad has no return key.
        .ledgerForm(canSave: model.canSave, dismissKeyboard: isEditingLimit ? { isEditingLimit = false } : nil) {
            let hasSaved = model.save()
            if hasSaved { onSave() }
            close(hasSaved)
        }
        .navigationTitle(model.isNew ? Text("New Budget", bundle: .module) : Text("Edit Budget", bundle: .module))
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

    private func close(_ hasSaved: Bool) {
        if hasSaved { dismiss() } else { saveFailed = true }
    }

    @ViewBuilder
    private var categoryRow: some View {
        if model.isNew {
            categoryButton
        } else {
            categoryLabel.accessibilityElement(children: .combine)
        }
    }

    private var categoryButton: some View {
        Button {
            // A field left focused gets the keyboard back on return.
            isEditingLimit = false
            isChoosingCategory = true
        } label: {
            HStack {
                categoryLabel
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.inkSecondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var categoryLabel: some View {
        FormRowLabel(
            symbol: model.selectedCategory.map { IconCode.symbolName(for: $0.icon) } ?? "square.grid.2x2",
            colorHex: model.selectedCategory?.colorHex ?? "#8E8E93",
            title: model.selectedParent.map { Text(verbatim: $0.name) } ?? Text("Category", bundle: .module),
            value: model.selectedCategory.map { Text(verbatim: $0.name) } ?? Text("Choose", bundle: .module)
        )
    }

    /// Asks first, because it is easy to tap by mistake.
    private var removeButton: some View {
        Button(role: .destructive) {
            isConfirmingRemoval = true
        } label: {
            removeTitle
                .foregroundStyle(Theme.negative)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
        }
    }

    /// Names the same months as `period`.
    private var removeTitle: Text {
        let first = name(of: model.month)
        guard let next = model.nextChange else {
            return Text("Remove From \(first) On", bundle: .module)
        }
        return next.previous == model.month
            ? Text("Remove for \(first) Only", bundle: .module)
            : Text("Remove From \(first) to \(name(of: next.previous))", bundle: .module)
    }

    private var removalQuestion: Text {
        Text("Remove the \(model.selectedCategory?.name ?? "") budget?", bundle: .module)
    }

    /// Names the same months as `removeTitle`.
    private var removalEffect: Text {
        let first = name(of: model.month)
        guard let next = model.nextChange else {
            return Text("There will be no limit from \(first) on. Earlier months stay as they are.", bundle: .module)
        }
        return next.previous == model.month
            ? Text("There will be no limit in \(first). Other months stay as they are.", bundle: .module)
            : Text("There will be no limit from \(first) to \(name(of: next.previous)). Other months stay as they are.", bundle: .module)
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
        if model.isRemovedAtNextChange {
            // Names one month only: a later one can have a budget again.
            return next.previous == model.month
                ? Text("Applies to \(first) only. There is no budget in \(name(of: next)), and later months stay as they are.", bundle: .module)
                : Text("Applies from \(first) to \(name(of: next.previous)). There is no budget in \(name(of: next)), and later months stay as they are.", bundle: .module)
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
                mode: .create, month: MonthKey(date: .now, calendar: .ledger), resolver: BudgetResolver([]),
                categories: HouseholdDefaults.categories(),
                repository: InMemoryBudgetRepository(store: InMemoryLedgerStore())
            ),
            calendar: .ledger
        )
    }
}
