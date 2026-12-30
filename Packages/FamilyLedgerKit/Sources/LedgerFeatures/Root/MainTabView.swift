import LedgerCore
import SwiftUI

/// Top-level tab navigation.
struct MainTabView: View {
    let repositories: LedgerRepositories
    let session: Session
    @State private var selectedTab: AppTab = .transactions
    /// Owned here, not by Settings, so the switch keeps its state while Settings is rebuilt.
    @State private var networkSwitch: NetworkSwitchModel?
    /// Owned here so the badge does not depend on the tab that is open.
    @State private var currentBudgets: CurrentBudgetsModel
    /// Works with `currentBudgets`, so on every tab too. `nil` without notifications.
    @State private var budgetMonitor: BudgetMonitor?
    /// Owned here, so due transactions are recorded whatever tab is open.
    @State private var recurringRunner: RecurringRunner
    /// Goes up to make the Budgets tab show the current month.
    @State private var currentMonthRequest = 0
    @Binding private var openedNotification: LocalNotification.ID?

    init(
        repositories: LedgerRepositories, session: Session, networkControl: (any NetworkControl)?,
        notifier: (any LocalNotifier)? = nil, openedNotification: Binding<LocalNotification.ID?> = .constant(nil)
    ) {
        self.repositories = repositories
        self.session = session
        _openedNotification = openedNotification
        let currentBudgets = CurrentBudgetsModel(repositories: repositories)
        _currentBudgets = State(initialValue: currentBudgets)
        _budgetMonitor = State(initialValue: notifier.map {
            BudgetMonitor(currentBudgets: currentBudgets, household: session.householdID, notifier: $0)
        })
        _recurringRunner = State(initialValue: RecurringRunner(repository: repositories.recurringRules, userID: session.userID))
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
            LedgerTabBar(selection: $selectedTab, currentBudgets: currentBudgets)
        }
        .lightStatusBar()
        .ignoresSafeArea(.keyboard)
        .task(id: currentBudgets.load) { await currentBudgets.observe() }
        .modifier(BudgetAlerts(monitor: budgetMonitor))
        .task(id: recurringRunner.attempt) { await recurringRunner.observe() }
        .onReturn {
            currentBudgets.followCurrentMonth()
            recurringRunner.resume()
        }
        .onChange(of: selectedTab) { currentBudgets.followCurrentMonth() }
        .task {
            // A new day, and with it a new month, can begin while the app is open and nobody touches it.
            for await _ in NotificationCenter.default.notifications(named: .NSCalendarDayChanged).map({ _ in }) {
                currentBudgets.followCurrentMonth()
                recurringRunner.resume()
            }
        }
        // Also the first value: a tap may have started the app.
        .onChange(of: openedNotification, initial: true) { openNotification() }
    }

    private func openNotification() {
        guard let id = openedNotification else { return }
        openedNotification = nil
        guard BudgetMonitor.isAlert(id) else { return }
        currentMonthRequest += 1
        selectedTab = .budgets
    }

    @ViewBuilder
    private func content(of tab: AppTab) -> some View {
        switch tab {
        case .transactions:
            TransactionListView(repositories: repositories, userID: session.userID)
        case .reports:
            ReportView(repositories: repositories)
        case .budgets:
            BudgetListView(repositories: repositories, monitor: budgetMonitor, currentMonthRequest: currentMonthRequest)
        case .wallets:
            WalletListView(repository: repositories.wallets)
        case .settings:
            SettingsView(repositories: repositories, userID: session.userID, networkSwitch: networkSwitch)
        }
    }
}

/// Reads the budgets in a body of its own, so a new expense does not evaluate the tabs again.
private struct BudgetAlerts: ViewModifier {
    let monitor: BudgetMonitor?

    func body(content: Content) -> some View {
        content.task(id: monitor?.trigger) { await monitor?.check() }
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
