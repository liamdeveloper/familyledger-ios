import LedgerCore
import SwiftUI

/// Lists wallets with the total balance. Tap to edit, swipe to archive or restore.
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
    private let repository: any WalletRepository

    init(repository: any WalletRepository) {
        self.repository = repository
        _model = State(initialValue: WalletListModel(repository: repository))
    }

    var body: some View {
        content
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
            }
            .alert(Text("Couldn't Save the Change", bundle: .module), isPresented: $model.writeFailed) {}
            .task { await model.observe() }
    }

    @ViewBuilder
    private var content: some View {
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
        } else if model.wallets.isEmpty {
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
                .buttonStyle(.borderedProminent)
            }
        } else {
            list
        }
    }

    private var list: some View {
        List {
            Section {
                LabeledContent {
                    Text(verbatim: model.totalBalance.formatted())
                        .font(.title2.bold())
                        .foregroundStyle(model.totalBalance < .zero ? .red : .primary)
                } label: {
                    Text("Total Balance", bundle: .module)
                }
            }
            Section {
                ForEach(model.activeWallets) { wallet in
                    row(for: wallet)
                        .swipeActions {
                            Button {
                                model.setArchived(true, for: wallet)
                            } label: {
                                Label {
                                    Text("Archive", bundle: .module)
                                } icon: {
                                    Image(systemName: "archivebox")
                                }
                            }
                            .tint(.orange)
                        }
                }
            }
            if !model.archivedWallets.isEmpty {
                Section {
                    ForEach(model.archivedWallets) { wallet in
                        row(for: wallet)
                            .foregroundStyle(.secondary)
                            .swipeActions {
                                Button {
                                    model.setArchived(false, for: wallet)
                                } label: {
                                    Label {
                                        Text("Restore", bundle: .module)
                                    } icon: {
                                        Image(systemName: "arrow.uturn.backward")
                                    }
                                }
                                .tint(.blue)
                            }
                    }
                } header: {
                    Text("Archived", bundle: .module)
                }
            }
        }
    }

    private func row(for wallet: Wallet) -> some View {
        Button {
            editorRoute = .edit(wallet)
        } label: {
            LabeledContent {
                Text(verbatim: wallet.balance.formatted())
                    .foregroundStyle(wallet.balance < .zero ? .red : .secondary)
            } label: {
                Label {
                    Text(verbatim: wallet.name)
                } icon: {
                    Image(systemName: wallet.icon)
                }
            }
        }
        .tint(.primary)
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
