import LedgerCore
import SwiftUI

/// The budgets of one month: what may be spent in each category. Tap one to change or remove it.
struct BudgetListView: View {
    private enum EditorRoute: Identifiable {
        case create
        case edit(LedgerCore.Category.ID)

        var id: String {
            switch self {
            case .create: "create"
            case .edit(let category): category.rawValue
            }
        }
    }

    @State private var model: BudgetListModel
    @State private var editorRoute: EditorRoute?

    init(repositories: LedgerRepositories) {
        _model = State(initialValue: BudgetListModel(repositories: repositories))
    }

    var body: some View {
        List {
            if model.hasLoaded && !model.rows.isEmpty {
                ForEach(model.rows) { row in
                    self.row(row)
                        .ledgerRow()
                }
            } else {
                placeholder
                    .frame(maxWidth: .infinity)
                    .padding(.top, 24)
                    .ledgerRow()
            }
        }
        .ledgerList()
        .contentMargins(.top, 14, for: .scrollContent)
        .contentMargins(.bottom, FloatingAddButton.listMargin, for: .scrollContent)
        .ledgerSurface()
        .overlay(alignment: .bottomTrailing) {
            FloatingAddButton(title: Text("Add Budget", bundle: .module)) { editorRoute = .create }
                .disabled(!model.hasLoaded)
        }
        .tabBarSpace()
        // As in Reports: keeps the glass of the month buttons dark on iOS 26.
        .padding(.top, 8)
        .ledgerScreen()
        .toolbar {
            MonthBar(
                month: model.month, calendar: model.calendar,
                showPrevious: model.showPreviousMonth, showNext: model.showNextMonth
            )
        }
        .sheet(item: $editorRoute) { route in
            NavigationStack {
                BudgetEditorView(
                    model: BudgetEditorModel(
                        mode: mode(for: route), month: model.month, resolver: model.resolver,
                        categories: model.categories, repository: model.repositories.budgets
                    ),
                    calendar: model.calendar
                )
            }
            .ledgerNavigation()
        }
        .task(id: model.attempt) { await model.observeBudgets() }
        .task(id: model.attempt) { await model.observeCategories() }
        .onReturn { model.followCurrentMonth() }
    }

    private func mode(for route: EditorRoute) -> BudgetEditorModel.Mode {
        switch route {
        case .create: .create
        case .edit(let category): .edit(category)
        }
    }

    /// A parent that is only here because of its children has nothing to edit.
    @ViewBuilder
    private func row(_ row: BudgetListModel.Row) -> some View {
        if row.limit == nil {
            BudgetRow(row: row)
        } else {
            Button {
                editorRoute = .edit(row.id)
            } label: {
                BudgetRow(row: row)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var placeholder: some View {
        if model.loadFailed {
            ContentUnavailableView {
                Label {
                    Text("Couldn't Load Budgets", bundle: .module)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.triangle")
                }
            } actions: {
                Button {
                    model.reload()
                } label: {
                    Text("Try Again", bundle: .module)
                }
                .buttonStyle(AccentButtonStyle())
            }
        } else if model.hasLoaded {
            ContentUnavailableView {
                Label {
                    Text("No Budgets", bundle: .module)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "target")
                }
            } description: {
                Text(
                    "Set how much you want to spend in a category each month. A budget applies from the month you set it, until you change it.",
                    bundle: .module
                )
            }
        } else {
            ProgressView()
        }
    }
}

private struct BudgetRow: View {
    let row: BudgetListModel.Row
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    label
                    limit
                        .padding(.leading, CategoryLabel.textInset(isChild: row.isChild))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                HStack(spacing: 8) {
                    // Otherwise a very large amount leaves no width at all for the name.
                    label.frame(minWidth: CategoryLabel.textInset(isChild: row.isChild) + 110)
                    limit
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var label: some View { CategoryLabel(category: row.category, isChild: row.isChild) }

    @ViewBuilder
    private var limit: some View {
        if let limit = row.limit {
            Text(verbatim: limit.formatted())
                .fontWeight(row.isChild ? .regular : .semibold)
                .monospacedDigit()
                .lineLimit(1)
                // Room for 15 digits in the row of a child, also at the largest text size.
                .minimumScaleFactor(0.35)
                // A long name wraps instead of shrinking the amount.
                .layoutPriority(1)
        } else {
            Text("No limit", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(Theme.inkSecondary)
        }
    }
}

#Preview {
    let categories = HouseholdDefaults.categories()
    let month = MonthKey(date: .now, calendar: .ledger)
    let budgets = categories.filter { $0.kind == .expense }.enumerated().compactMap { index, category in
        index.isMultiple(of: 3) ? Budget(categoryId: category.id, month: month, limit: Money(minorUnits: Int64(index + 1) * 500_000)) : nil
    }
    return NavigationStack {
        BudgetListView(repositories: .inMemory(store: InMemoryLedgerStore(categories: categories, budgets: budgets)))
            .inlineNavigationTitle()
    }
}
