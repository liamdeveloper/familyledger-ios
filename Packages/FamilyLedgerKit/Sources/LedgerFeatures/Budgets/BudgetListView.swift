import LedgerCore
import SwiftUI

/// The budgets of one month: what may be spent in each category, and what already was. Tap one to
/// change or remove it.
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
    @State private var hasSaved = false
    private let monitor: BudgetMonitor?
    private let currentMonthRequest: Int

    /// - Parameters:
    ///   - monitor: Asks for the permission to send notifications after a budget was saved.
    ///   - currentMonthRequest: Show the current month when it changes.
    init(repositories: LedgerRepositories, monitor: BudgetMonitor? = nil, currentMonthRequest: Int = 0) {
        self.monitor = monitor
        self.currentMonthRequest = currentMonthRequest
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
        .sheet(item: $editorRoute, onDismiss: askForPermission) { route in
            NavigationStack {
                BudgetEditorView(
                    model: BudgetEditorModel(
                        mode: mode(for: route), month: model.month, resolver: model.resolver,
                        categories: model.categories, repository: model.repositories.budgets
                    ),
                    calendar: model.calendar,
                    onSave: { hasSaved = true }
                )
            }
            .ledgerNavigation()
        }
        .task(id: model.transactionsLoad) { await model.observeTransactions() }
        .task(id: model.attempt) { await model.observeBudgets() }
        .task(id: model.attempt) { await model.observeCategories() }
        .onReturn { model.followCurrentMonth() }
        .onChange(of: currentMonthRequest) { model.showCurrentMonth() }
    }

    /// Only once the form is gone, so the question of iOS does not come up over it.
    private func askForPermission() {
        guard hasSaved else { return }
        hasSaved = false
        Task { await monitor?.askForPermission() }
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
        VStack(alignment: .leading, spacing: 8) {
            title
            if row.limit != nil {
                VStack(alignment: .leading, spacing: 4) {
                    SpendingBar(progress: row.progress, height: 8, track: Theme.track)
                    details
                }
                .padding(.leading, CategoryLabel.textInset(isChild: row.isChild))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: row.spokenText))
    }

    private var title: some View {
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
    }

    /// Without the transactions the space is kept, so the rows do not move when they arrive.
    private var details: some View {
        let progress = row.progress
        let spent = Text("Spent \(progress?.percent ?? 0)%: \((progress?.spent ?? .zero).formatted())", bundle: .module)
        let left = HStack(spacing: 4) {
            if let symbol = progress?.level.symbolName { Image(systemName: symbol) }
            Text(verbatim: progress?.leftText ?? "")
        }
        .foregroundStyle(progress?.level == .exceeded ? Theme.negative : Theme.inkSecondary)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                spent
                Spacer(minLength: 0)
                left
            }
            VStack(alignment: .leading, spacing: 2) {
                spent
                left
            }
        }
        .font(.footnote)
        .foregroundStyle(Theme.inkSecondary)
        .monospacedDigit()
        .lineLimit(1)
        // Room for 15 digits and the percentage of a limit of 1đ, also at the largest text size.
        .minimumScaleFactor(0.2)
        .opacity(progress == nil ? 0 : 1)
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
    let transactions = budgets.enumerated().map { index, budget in
        LedgerTransaction(
            amount: Money(minorUnits: budget.limit.minorUnits / 10 * Int64(index * 4 + 1)), kind: .expense,
            walletId: .init(rawValue: "cash"), categoryId: budget.categoryId, date: .now, createdBy: .init(rawValue: "preview")
        )
    }
    let store = InMemoryLedgerStore(categories: categories, transactions: transactions, budgets: budgets)
    return NavigationStack {
        BudgetListView(repositories: .inMemory(store: store))
            .inlineNavigationTitle()
    }
}
