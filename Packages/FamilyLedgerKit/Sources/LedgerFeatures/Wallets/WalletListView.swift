import LedgerCore
import SwiftUI

/// Lists wallets with the total balance. The info button edits a wallet, a swipe hides or shows it.
struct WalletListView: View {
    private enum EditorRoute: Identifiable {
        case create
        case edit(Wallet)

        var id: String {
            switch self {
            case .create: "create"
            case .edit(let wallet): wallet.id.rawValue
            }
        }
    }

    @State private var model: WalletListModel
    @State private var editorRoute: EditorRoute?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let repository: any WalletRepository

    init(repository: any WalletRepository) {
        self.repository = repository
        _model = State(initialValue: WalletListModel(repository: repository))
    }

    var body: some View {
        VStack(spacing: 0) {
            if !dynamicTypeSize.isAccessibilitySize { header }
            list
                .alert(Text("Couldn't Save the Change", bundle: .module), isPresented: $model.writeFailed) {}
                .ledgerSurface()
                .tabBarSpace()
        }
        .ledgerScreen()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    editorRoute = .create
                } label: {
                    Label {
                        Text("Add Wallet", bundle: .module)
                    } icon: {
                        Image(systemName: "plus")
                    }
                }
            }
        }
        .sheet(item: $editorRoute) { route in
            NavigationStack {
                WalletEditorView(model: WalletEditorModel(mode: mode(for: route), repository: repository))
            }
            .ledgerNavigation()
        }
        .task { await model.observe() }
    }

    private var header: some View {
        VStack(spacing: 0) {
            Text("Total Balance", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(Theme.onHeaderSecondary)
            Text(verbatim: model.totalBalance.formatted())
                .font(.largeTitle.bold())
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .foregroundStyle(Theme.onHeader)
        }
        .opacity(model.hasLoaded ? 1 : 0)
        .accessibilityElement(children: .combine)
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 24)
    }

    private var list: some View {
        List {
            if dynamicTypeSize.isAccessibilitySize { header.headerRow() }
            if model.loadFailed || !model.hasLoaded || model.wallets.isEmpty {
                emptyState
                    .frame(maxWidth: .infinity)
                    .padding(.top, 24)
                    .ledgerRow()
            } else {
                wallets
            }
        }
        .ledgerList()
        .contentMargins(.top, dynamicTypeSize.isAccessibilitySize ? 0 : 14, for: .scrollContent)
    }

    @ViewBuilder
    private var emptyState: some View {
        if model.loadFailed {
            ContentUnavailableView {
                Label {
                    Text("Couldn't Load Wallets", bundle: .module)
                } icon: {
                    Image(systemName: "exclamationmark.triangle")
                }
            }
        } else if !model.hasLoaded {
            ProgressView()
        } else {
            ContentUnavailableView {
                Label {
                    Text("No Wallets", bundle: .module)
                } icon: {
                    Image(systemName: "wallet.bifold")
                }
            } description: {
                Text("Add a wallet for each place you keep money, like cash or a bank account.", bundle: .module)
            } actions: {
                Button {
                    editorRoute = .create
                } label: {
                    Text("Add Wallet", bundle: .module)
                }
                .buttonStyle(AccentButtonStyle())
            }
        }
    }

    @ViewBuilder
    private var wallets: some View {
        Section {
            ForEach(model.activeWallets) { wallet in
                row(for: wallet)
                    .swipeActions {
                        Button {
                            model.setArchived(true, for: wallet)
                        } label: {
                            Label {
                                Text("Hide", bundle: .module)
                            } icon: {
                                Image(systemName: "eye.slash")
                            }
                        }
                        .tint(.orange)
                    }
            }
        }
        .listSectionSeparator(.hidden)
        if !model.archivedWallets.isEmpty {
            Section {
                ForEach(model.archivedWallets) { wallet in
                    row(for: wallet)
                        .opacity(0.6)
                        .swipeActions {
                            Button {
                                model.setArchived(false, for: wallet)
                            } label: {
                                Label {
                                    Text("Show", bundle: .module)
                                } icon: {
                                    Image(systemName: "eye")
                                }
                            }
                            .tint(.blue)
                        }
                }
            } header: {
                Text("Hidden", bundle: .module)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.inkSecondary)
                    .listRowInsets(EdgeInsets(top: 12, leading: 20, bottom: 4, trailing: 20))
            }
            .listSectionSeparator(.hidden)
        }
    }

    /// Puts the balance under the name at accessibility text sizes, where they don't fit side by side.
    private var rowLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 12))
    }

    private func row(for wallet: Wallet) -> some View {
        HStack(spacing: 12) {
            CategoryIcon(wallet, size: 46)
            rowLayout {
                Text(verbatim: wallet.name)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: wallet.balance.formatted())
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .foregroundStyle(wallet.balance < .zero ? Theme.negative : Theme.ink)
                    // A long name wraps instead of shrinking the amount.
                    .layoutPriority(1)
            }
            .fontWeight(.semibold)
            .accessibilityElement(children: .combine)
            InfoButton(name: wallet.name) { editorRoute = .edit(wallet) }
        }
        .ledgerRow(trailing: 8)
    }

    private func mode(for route: EditorRoute) -> WalletEditorModel.Mode {
        switch route {
        case .create: .create
        case .edit(let wallet): .edit(wallet)
        }
    }
}

#Preview {
    NavigationStack {
        WalletListView(repository: InMemoryWalletRepository(store: InMemoryLedgerStore(wallets: [
            Wallet(name: "Cash", icon: "banknote", initialBalance: 1_500_000),
            Wallet(name: "Bank", icon: "building.columns", initialBalance: 25_000_000),
            Wallet(name: "Old card", icon: "creditcard", initialBalance: -200_000, isArchived: true),
        ])))
        .navigationTitle(Text(verbatim: "Wallets"))
    }
}
