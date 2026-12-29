/// Everything the features need from the data layer. The app target passes in the Firebase
/// implementation; tests and previews use in-memory fakes.
public struct AppDependencies: Sendable {
    public let bootstrapper: SessionBootstrapper
    /// Repositories only exist once the session, and so the household, is known.
    public let makeRepositories: @Sendable (Session) -> LedgerRepositories
    /// For the DEBUG-only offline switch; `nil` for fakes.
    public let networkControl: (any NetworkControl)?

    public init(
        bootstrapper: SessionBootstrapper,
        makeRepositories: @escaping @Sendable (Session) -> LedgerRepositories,
        networkControl: (any NetworkControl)? = nil
    ) {
        self.bootstrapper = bootstrapper
        self.makeRepositories = makeRepositories
        self.networkControl = networkControl
    }
}

/// The repositories of one household.
public struct LedgerRepositories: Sendable {
    public let wallets: any WalletRepository
    public let categories: any CategoryRepository
    public let transactions: any TransactionRepository
    public let budgets: any BudgetRepository
    public let recurringRules: any RecurringRuleRepository

    public init(
        wallets: any WalletRepository,
        categories: any CategoryRepository,
        transactions: any TransactionRepository,
        budgets: any BudgetRepository,
        recurringRules: any RecurringRuleRepository
    ) {
        self.wallets = wallets
        self.categories = categories
        self.transactions = transactions
        self.budgets = budgets
        self.recurringRules = recurringRules
    }
}
