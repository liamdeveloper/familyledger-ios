import LedgerCore
import SwiftUI

/// Top-level tab navigation. Tabs without a screen yet show a placeholder.
struct MainTabView: View {
    let repositories: LedgerRepositories
    @State private var selectedTab: AppTab = .transactions

    var body: some View {
        TabView(selection: $selectedTab) {
            ForEach(AppTab.allCases) { tab in
                Tab(value: tab) {
                    NavigationStack {
                        content(of: tab)
                            .navigationTitle(tab.title)
                    }
                } label: {
                    Label(tab.title, systemImage: tab.systemImage)
                }
            }
        }
    }

    @ViewBuilder
    private func content(of tab: AppTab) -> some View {
        switch tab {
        case .wallets:
            WalletListView(repository: repositories.wallets)
        case .settings:
            #if DEBUG
            LiveDataDebugView(repositories: repositories)
            #else
            placeholder(for: tab)
            #endif
        case .transactions:
            placeholder(for: tab)
        }
    }

    private func placeholder(for tab: AppTab) -> some View {
        ContentUnavailableView(tab.title, systemImage: tab.systemImage)
    }
}

enum AppTab: String, CaseIterable, Identifiable {
    case transactions
    case wallets
    case settings

    var id: Self { self }

    var title: String {
        switch self {
        case .transactions: String(localized: "Transactions", bundle: .module)
        case .wallets: String(localized: "Wallets", bundle: .module)
        case .settings: String(localized: "Settings", bundle: .module)
        }
    }

    var systemImage: String {
        switch self {
        case .transactions: "list.bullet.rectangle"
        case .wallets: "wallet.bifold"
        case .settings: "gearshape"
        }
    }
}
