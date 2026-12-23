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
    @State private var isShowingEditorDataFailure = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(repositories: LedgerRepositories, userID: UserID) {
        _model = State(initialValue: TransactionListModel(repositories: repositories, userID: userID))
    }

    var body: some View {
        VStack(spacing: 0) {
            if !dynamicTypeSize.isAccessibilitySize { header }
            List {
                if dynamicTypeSize.isAccessibilitySize { header.headerRow() }
                if model.hasLoaded && !model.transactions.isEmpty {
                    dayGroups
                } else {
                    emptyState
                        .frame(maxWidth: .infinity)
                        .padding(.top, 24)
                        .ledgerRow()
                }
            }
            .ledgerList()
            // Lets the last row scroll clear of the add button.
            .contentMargins(.bottom, 88, for: .scrollContent)
            .alert(Text("Couldn't Save the Change", bundle: .module), isPresented: $model.writeFailed) {}
            .alert(editorDataFailureTitle, isPresented: $isShowingEditorDataFailure) {
                Button {
                    model.reloadEditorData()
                } label: {
                    Text("Try Again", bundle: .module)
                }
                Button(role: .cancel) {
                } label: {
                    Text("Cancel", bundle: .module)
                }
            }
            .ledgerSurface()
            .overlay(alignment: .bottomTrailing) { addButton }
            .tabBarSpace()
        }
        .ledgerScreen()
        .toolbar { monthBar }
        .sheet(item: $editorRoute) { route in
            NavigationStack {
                TransactionEditorView(model: editorModel(for: route), hasActiveWallet: model.hasActiveWallet)
            }
            .ledgerNavigation()
        }
        .task(id: model.month) { await model.observeTransactions() }
        .task(id: model.editorDataAttempt) { await model.observeWallets() }
        .task(id: model.editorDataAttempt) { await model.observeCategories() }
        // `onAppear` covers a return to the app on another tab.
        .onAppear { followCurrentMonth() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { followCurrentMonth() }
        }
    }

    /// Not while the form is open: it looks up the transaction being edited in the month on screen.
    private func followCurrentMonth() {
        if editorRoute == nil { model.followCurrentMonth() }
    }

    private var editorDataFailureTitle: Text {
        model.walletsFailed
            ? Text("Couldn't Load Wallets", bundle: .module)
            : Text("Couldn't Load Categories", bundle: .module)
    }

    private func openEditor(_ route: EditorRoute) {
        if model.canOpenEditor {
            editorRoute = route
        } else if model.editorDataFailed {
            isShowingEditorDataFailure = true
        }
    }

    private var header: some View {
        MonthHeader(summary: model.hasLoaded ? model.summary : MonthSummary(), hasLoaded: model.hasLoaded)
    }

    private var addButton: some View {
        Button {
            openEditor(.create)
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Theme.onLight)
                .frame(width: 58, height: 58)
                .background(Circle().fill(Theme.accent))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!model.canOpenEditor && !model.editorDataFailed)
        .shadow(color: .black.opacity(0.3), radius: 8, y: 6)
        .accessibilityLabel(Text("Add Transaction", bundle: .module))
        .padding(.trailing, 20)
        .padding(.bottom, 16)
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
            }
        }
    }

    @ToolbarContentBuilder
    private var monthBar: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Button {
                model.showPreviousMonth()
            } label: {
                Label {
                    Text("Previous Month", bundle: .module)
                } icon: {
                    Image(systemName: "chevron.left")
                }
            }
        }
        ToolbarItem(placement: .principal) {
            Text(model.month.firstDay(in: model.calendar), format: .dateTime.month(.wide).year())
                .font(.headline)
                .foregroundStyle(Theme.onHeader)
                .accessibilityAddTraits(.isHeader)
        }
        ToolbarItem(placement: .primaryAction) {
            Button {
                model.showNextMonth()
            } label: {
                Label {
                    Text("Next Month", bundle: .module)
                } icon: {
                    Image(systemName: "chevron.right")
                }
            }
        }
    }

    private var dayGroups: some View {
        ForEach(model.dayGroups) { group in
            Section {
                ForEach(group.transactions) { transaction in
                    row(for: transaction)
                        .ledgerRow()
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
                ViewThatFits(in: .horizontal) {
                    HStack {
                        dayTitle(group)
                        Spacer()
                        dayNet(group)
                    }
                    VStack(alignment: .leading) {
                        dayTitle(group)
                        dayNet(group)
                    }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.inkSecondary)
                .listRowInsets(EdgeInsets(top: 12, leading: 20, bottom: 4, trailing: 20))
            }
            .listSectionSeparator(.hidden)
        }
    }

    private func dayTitle(_ group: TransactionDayGroup) -> some View {
        Text(group.day, format: .dateTime.weekday(.wide).day().month())
    }

    private func dayNet(_ group: TransactionDayGroup) -> some View {
        Text(verbatim: group.net.formatted())
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    /// Puts the amount under the category at accessibility text sizes, where they don't fit side by side.
    private var rowLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 12))
    }

    private func row(for transaction: LedgerTransaction) -> some View {
        let category = model.category(id: transaction.categoryId)
        let wallet = model.wallet(id: transaction.walletId)
        return Button {
            openEditor(.edit(transaction))
        } label: {
            HStack(spacing: 12) {
                CategoryIcon(symbol: category.map { IconCode.symbolName(for: $0.icon) } ?? "questionmark", colorHex: category?.colorHex ?? "#8E8E93", size: 42)
                rowLayout {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: category?.name ?? "—")
                            .fontWeight(.semibold)
                        Text(verbatim: transaction.note.isEmpty ? (wallet?.name ?? "") : transaction.note)
                            .font(.caption)
                            .foregroundStyle(Theme.inkSecondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: Self.signedText(for: transaction))
                        .fontWeight(transaction.kind == .income ? .bold : .semibold)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(transaction.kind == .income ? Theme.income : Theme.ink)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
            latestVersion: { [model] id in model.latestVersion(of: id) },
            didSave: { [model] new, old in model.showMonth(of: new, replacing: old) }
        )
    }
}

#Preview {
    let cash = Wallet(name: "Cash", icon: "cash", initialBalance: 1_000_000)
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
