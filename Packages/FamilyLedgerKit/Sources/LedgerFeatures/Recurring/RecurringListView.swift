import LedgerCore
import SwiftUI

/// Transactions that repeat, such as rent or a salary, with the day each one is due next. Tap one
/// to change or stop it.
struct RecurringListView: View {
    private enum EditorRoute: Identifiable {
        case create
        case edit(RecurringRule)

        var id: String {
            switch self {
            case .create: "create"
            case .edit(let rule): rule.id.rawValue
            }
        }
    }

    @State private var model: RecurringListModel
    @State private var editorRoute: EditorRoute?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(repositories: LedgerRepositories, userID: UserID) {
        _model = State(initialValue: RecurringListModel(repositories: repositories, userID: userID))
    }

    var body: some View {
        List {
            if model.hasLoaded {
                notice
                    .ledgerRow()
            }
            if model.hasLoaded && !model.isEmpty {
                rules
            } else {
                placeholder
                    .frame(maxWidth: .infinity)
                    .padding(.top, 24)
                    .ledgerRow()
            }
        }
        .ledgerList()
        .contentMargins(.top, 14, for: .scrollContent)
        .ledgerSurface()
        .tabBarSpace()
        .ledgerScreen()
        .navigationTitle(Text("Recurring", bundle: .module))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    editorRoute = .create
                } label: {
                    Label {
                        Text("Add Recurring Transaction", bundle: .module)
                    } icon: {
                        Image(systemName: "plus")
                    }
                }
                .disabled(!model.hasLoaded)
            }
        }
        .sheet(item: $editorRoute) { route in
            NavigationStack {
                RecurringEditorView(model: editorModel(for: route))
            }
            .ledgerNavigation()
        }
        .task(id: model.attempt) { await model.observeRules() }
        .task(id: model.attempt) { await model.observeWallets() }
        .task(id: model.attempt) { await model.observeCategories() }
        .onReturn { model.followToday() }
        .task {
            // A new day can begin while the screen is open and nobody touches it.
            for await _ in NotificationCenter.default.notifications(named: .NSCalendarDayChanged).map({ _ in }) {
                model.followToday()
            }
        }
    }

    private func editorModel(for route: EditorRoute) -> RecurringEditorModel {
        let mode: RecurringEditorModel.Mode = switch route {
        case .create: .create
        case .edit(let rule): .edit(rule)
        }
        return RecurringEditorModel(
            mode: mode, wallets: model.wallets, categories: model.categories,
            repository: model.repositories.recurringRules, userID: model.userID,
            latestVersion: { [model] id in model.latestVersion(of: id) }, calendar: model.calendar
        )
    }

    /// Remove it once due transactions are recorded (T20).
    private var notice: some View {
        Label {
            Text("These transactions are not recorded automatically yet. Add them yourself when they are due.", bundle: .module)
        } icon: {
            Image(systemName: "info.circle")
        }
        .font(.footnote)
        .foregroundStyle(Theme.inkSecondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var rules: some View {
        Section {
            ForEach(model.activeRules) { rule in
                Button {
                    editorRoute = .edit(rule)
                } label: {
                    row(for: rule)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .ledgerRow()
            }
        }
        .listSectionSeparator(.hidden)
        if !model.endedRules.isEmpty {
            Section {
                // A row, not a section header: a header stays on screen without a background, and
                // at large text sizes the rows show through it.
                Text("Ended", bundle: .module)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.inkSecondary)
                    .accessibilityAddTraits(.isHeader)
                    .ledgerRow()
                    .listRowInsets(EdgeInsets(top: 12, leading: 20, bottom: 4, trailing: 20))
                // Nothing to tap: they cannot be changed any more.
                ForEach(model.endedRules) { rule in
                    row(for: rule)
                        .opacity(0.6)
                        .ledgerRow()
                }
            }
            .listSectionSeparator(.hidden)
        }
    }

    private func row(for rule: RecurringRule) -> some View {
        let category = model.category(id: rule.categoryId)
        return HStack(alignment: .top, spacing: 12) {
            CategoryIcon(category, size: 42)
            VStack(alignment: .leading, spacing: 2) {
                title(category.displayName, of: rule)
                Group {
                    Text(verbatim: model.schedule(of: rule))
                    Text(verbatim: rule.note.isEmpty ? (model.wallet(id: rule.walletId)?.name ?? "") : rule.note)
                        .lineLimit(1)
                }
                .font(.caption)
                .foregroundStyle(Theme.inkSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// The amount goes under the name at accessibility text sizes, where they don't fit side by side.
    /// Not with `AnyLayout` or a baseline alignment: both shrink an amount that has room.
    @ViewBuilder
    private func title(_ name: String, of rule: RecurringRule) -> some View {
        let name = Text(verbatim: name)
            .fontWeight(.semibold)
            .frame(maxWidth: .infinity, alignment: .leading)
        let amount = Text(verbatim: rule.signedText)
            .fontWeight(rule.kind == .income ? .bold : .semibold)
            .monospacedDigit()
            .lineLimit(1)
            // Room for 15 digits, also at the largest text size.
            .minimumScaleFactor(0.35)
            .foregroundStyle(rule.kind == .income ? Theme.income : Theme.ink)
        if dynamicTypeSize.isAccessibilitySize {
            name
            amount
        } else {
            HStack(alignment: .top, spacing: 8) {
                // Otherwise a very large amount leaves no width at all for the name.
                name.frame(minWidth: 90)
                // A long name wraps instead of shrinking the amount.
                amount.layoutPriority(1)
            }
        }
    }

    @ViewBuilder
    private var placeholder: some View {
        if model.loadFailed {
            ContentUnavailableView {
                Label {
                    Text("Couldn't Load Recurring Transactions", bundle: .module)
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
                    Text("No Recurring Transactions", bundle: .module)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "repeat")
                }
            } description: {
                Text("Add what repeats, like rent or a salary, to see when it is due next.", bundle: .module)
            }
        } else {
            ProgressView()
        }
    }
}

#Preview {
    let categories = HouseholdDefaults.categories()
    let cash = Wallet(name: "Cash", icon: "cash", initialBalance: 1_000_000)
    let today = DayKey(date: .now, calendar: .ledger)
    let rules = categories.prefix(5).enumerated().map { index, category in
        RecurringRule(
            amount: Money(minorUnits: Int64(index + 1) * 500_000), kind: category.kind, walletId: cash.id,
            categoryId: category.id, frequency: RecurrenceFrequency.allCases[index % 4], startDay: today.adding(days: index),
            isArchived: index == 4, createdBy: UserID(rawValue: "preview")
        )
    }
    return NavigationStack {
        RecurringListView(
            repositories: .inMemory(store: InMemoryLedgerStore(wallets: [cash], categories: categories, rules: rules)),
            userID: UserID(rawValue: "preview")
        )
    }
}
