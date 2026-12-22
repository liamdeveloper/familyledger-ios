import LedgerCore
import SwiftUI

/// The transactions of one month, grouped by day. Tap to edit, swipe to delete.
struct TransactionListView: View {
    private enum EditorRoute: Identifiable {
        case create
        case edit(LedgerTransaction)

        var id: String {
            switch self {
            case .create: "create"
            case .edit(let transaction): transaction.id.rawValue
            }
        }
    }

    @State private var model: TransactionListModel
    @State private var editorRoute: EditorRoute?

    init(repositories: LedgerRepositories, userID: UserID) {
        _model = State(initialValue: TransactionListModel(repositories: repositories, userID: userID))
    }

    var body: some View {
        // One List in every state, with the month bar as its first row: it keeps the standard
        // large-title behavior, which a bar pinned above the list would cover.
        List {
            Section {
                monthBar
            }
            if model.hasLoaded {
                dayGroups
            }
        }
        .overlay { emptyState }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    editorRoute = .create
                } label: {
                    Label {
                        Text("Add Transaction", bundle: .module)
                    } icon: {
                        Image(systemName: "plus")
                    }
                }
                .disabled(!model.canOpenEditor)
            }
        }
        .sheet(item: $editorRoute) { route in
            NavigationStack {
                TransactionEditorView(model: editorModel(for: route), hasActiveWallet: model.hasActiveWallet)
            }
        }
        .alert(Text("Couldn't Save the Change", bundle: .module), isPresented: $model.writeFailed) {}
        .task(id: model.month) { await model.observeTransactions() }
        .task { await model.observeWallets() }
        .task { await model.observeCategories() }
    }

    @ViewBuilder
    private var emptyState: some View {
        if model.loadFailed {
            ContentUnavailableView {
                Label {
                    Text("Couldn't Load Transactions", bundle: .module)
                } icon: {
                    Image(systemName: "exclamationmark.triangle")
                }
            }
        } else if !model.hasLoaded {
            ProgressView()
        } else if model.transactions.isEmpty {
            ContentUnavailableView {
                Label {
                    Text("No Transactions", bundle: .module)
                } icon: {
                    Image(systemName: "list.bullet.rectangle")
                }
            } description: {
                Text("Transactions you add for this month appear here.", bundle: .module)
            } actions: {
                Button {
                    editorRoute = .create
                } label: {
                    Text("Add Transaction", bundle: .module)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!model.canOpenEditor)
            }
        }
    }

    private var monthBar: some View {
        VStack(spacing: 8) {
            HStack {
                Button {
                    model.showPreviousMonth()
                } label: {
                    Label {
                        Text("Previous Month", bundle: .module)
                    } icon: {
                        Image(systemName: "chevron.left")
                    }
                    .labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
                Spacer()
                Text(model.month.firstDay(in: model.calendar), format: .dateTime.month(.wide).year())
                    .font(.headline)
                Spacer()
                Button {
                    model.showNextMonth()
                } label: {
                    Label {
                        Text("Next Month", bundle: .module)
                    } icon: {
                        Image(systemName: "chevron.right")
                    }
                    .labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
            }
            if model.hasLoaded {
                HStack {
                    summaryItem(Text("Income", bundle: .module), amount: model.summary.income, color: model.summary.income == .zero ? .primary : .green)
                    summaryItem(Text("Expense", bundle: .module), amount: model.summary.expense, color: model.summary.expense == .zero ? .primary : .red)
                    summaryItem(Text("Net", bundle: .module), amount: model.summary.net, color: .primary)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func summaryItem(_ title: Text, amount: Money, color: Color) -> some View {
        VStack(spacing: 2) {
            title.font(.caption).foregroundStyle(.secondary)
            Text(verbatim: amount.formatted())
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }

    private var dayGroups: some View {
        ForEach(model.dayGroups) { group in
            Section {
                ForEach(group.transactions) { transaction in
                    row(for: transaction)
                        .swipeActions {
                            Button(role: .destructive) {
                                model.delete(transaction)
                            } label: {
                                Label {
                                    Text("Delete", bundle: .module)
                                } icon: {
                                    Image(systemName: "trash")
                                }
                            }
                        }
                }
            } header: {
                HStack {
                    Text(group.day, format: .dateTime.weekday(.wide).day().month())
                    Spacer()
                    Text(verbatim: group.net.formatted())
                        .monospacedDigit()
                }
            }
        }
    }

    private func row(for transaction: LedgerTransaction) -> some View {
        let category = model.category(id: transaction.categoryId)
        let wallet = model.wallet(id: transaction.walletId)
        return Button {
            if model.canOpenEditor { editorRoute = .edit(transaction) }
        } label: {
            HStack(spacing: 12) {
                CategoryIcon(icon: category?.icon ?? "questionmark", colorHex: category?.colorHex ?? "#8E8E93")
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: category?.name ?? "—")
                    Text(verbatim: transaction.note.isEmpty ? (wallet?.name ?? "") : transaction.note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Text(verbatim: Self.signedText(for: transaction))
                    .monospacedDigit()
                    .foregroundStyle(transaction.kind == .income ? .green : .primary)
            }
        }
        .tint(.primary)
    }

    /// `+₫50.000` for income, `-₫50.000` for expense.
    nonisolated static func signedText(for transaction: LedgerTransaction) -> String {
        let signed = BalanceDelta.signedAmount(of: transaction)
        return signed > .zero ? "+" + signed.formatted() : signed.formatted()
    }

    private func editorModel(for route: EditorRoute) -> TransactionEditorModel {
        let mode: TransactionEditorModel.Mode = switch route {
        case .create: .create
        case .edit(let transaction): .edit(transaction)
        }
        return TransactionEditorModel(
            mode: mode,
            wallets: model.wallets,
            categories: model.categories,
            repository: model.repositories.transactions,
            userID: model.userID,
            latestVersion: { [model] id in model.latestVersion(of: id) }
        )
    }
}

#Preview {
    let cash = Wallet(name: "Cash", icon: "banknote", initialBalance: 1_000_000)
    let categories = HouseholdDefaults.categories()
    let food = categories.first { $0.kind == .expense }
    let salary = categories.first { $0.kind == .income }
    let user = UserID(rawValue: "preview")
    let store = InMemoryLedgerStore(wallets: [cash], categories: categories)
    let repositories = LedgerRepositories.inMemory(store: store)
    if let food, let salary {
        try? repositories.transactions.add(LedgerTransaction(amount: 45_000, kind: .expense, walletId: cash.id, categoryId: food.id, date: .now, note: "Phở", createdBy: user))
        try? repositories.transactions.add(LedgerTransaction(amount: 20_000_000, kind: .income, walletId: cash.id, categoryId: salary.id, date: .now.addingTimeInterval(-86_400), createdBy: user))
    }
    return NavigationStack {
        TransactionListView(repositories: repositories, userID: user)
            .navigationTitle(Text(verbatim: "Transactions"))
    }
}
