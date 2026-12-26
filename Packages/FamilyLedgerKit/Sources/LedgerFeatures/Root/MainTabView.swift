import LedgerCore
import SwiftUI

/// Top-level tab navigation.
struct MainTabView: View {
    let repositories: LedgerRepositories
    let session: Session
    @State private var selectedTab: AppTab = .transactions
    /// Owned here, not by Settings, so the switch keeps its state while Settings is rebuilt.
    @State private var networkSwitch: NetworkSwitchModel?

    init(repositories: LedgerRepositories, session: Session, networkControl: (any NetworkControl)?) {
        self.repositories = repositories
        self.session = session
        _networkSwitch = State(initialValue: networkControl.map { NetworkSwitchModel(control: $0) })
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            ForEach(AppTab.allCases) { tab in
                Tab(value: tab) {
                    NavigationStack {
                        content(of: tab)
                            .navigationTitle(tab.title)
                            .inlineNavigationTitle()
                            // Tabs have no text fields. On a wide screen they show around a sheet,
                            // and its keyboard would push the buttons up.
                            .ignoresSafeArea(.keyboard)
                    }
                    .ledgerNavigation()
                    .hidingSystemTabBar()
                } label: {
                    Label(tab.title, systemImage: tab.systemImage)
                }
            }
        }
        .overlay(alignment: .bottom) {
            LedgerTabBar(selection: $selectedTab)
        }
        .lightStatusBar()
        .ignoresSafeArea(.keyboard)
    }

    @ViewBuilder
    private func content(of tab: AppTab) -> some View {
        switch tab {
        case .transactions:
            TransactionListView(repositories: repositories, userID: session.userID)
        case .reports:
            ReportView(repositories: repositories)
        case .budgets:
            BudgetListView(repositories: repositories)
        case .wallets:
            WalletListView(repository: repositories.wallets)
        case .settings:
            SettingsView(repositories: repositories, networkSwitch: networkSwitch)
        }
    }
}

enum AppTab: String, CaseIterable, Identifiable {
    case transactions
    case reports
    case budgets
    case wallets
    case settings

    var id: Self { self }

    var title: String {
        switch self {
        case .transactions: String(localized: "Transactions", bundle: .module)
        case .reports: String(localized: "Reports", bundle: .module)
        case .budgets: String(localized: "Budgets", bundle: .module)
        case .wallets: String(localized: "Wallets", bundle: .module)
        case .settings: String(localized: "Settings", bundle: .module)
        }
    }

    var systemImage: String {
        switch self {
        case .transactions: "list.bullet.rectangle"
        case .reports: "chart.pie"
        case .budgets: "target"
        case .wallets: "wallet.bifold"
        case .settings: "gearshape"
        }
    }
}
