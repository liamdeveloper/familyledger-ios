import Foundation

public struct InMemoryWalletRepository: WalletRepository {
    private let store: InMemoryLedgerStore

    public init(store: InMemoryLedgerStore) {
        self.store = store
    }

    public func wallets() -> AsyncThrowingStream<[Wallet], any Error> { store.walletStream() }
    public func add(_ wallet: Wallet) throws { store.addWallet(wallet) }
    public func update(_ wallet: Wallet) throws { try store.updateWallet(wallet) }
}

public struct InMemoryCategoryRepository: CategoryRepository {
    private let store: InMemoryLedgerStore

    public init(store: InMemoryLedgerStore) {
        self.store = store
    }

    public func categories() -> AsyncThrowingStream<[Category], any Error> { store.categoryStream() }
    public func add(_ category: Category) throws { store.addCategory(category) }
    public func update(_ category: Category) throws { try store.updateCategory(category) }
}

public struct InMemoryTransactionRepository: TransactionRepository {
    private let store: InMemoryLedgerStore

    public init(store: InMemoryLedgerStore) {
        self.store = store
    }

    public func transactions(in month: MonthKey) -> AsyncThrowingStream<[LedgerTransaction], any Error> {
        store.transactionStream(in: month)
    }

    public func add(_ transaction: LedgerTransaction) throws { try store.addTransaction(transaction) }

    public func update(_ transaction: LedgerTransaction, replacing old: LedgerTransaction) throws {
        try store.updateTransaction(transaction, replacing: old)
    }

    public func delete(_ transaction: LedgerTransaction) throws { try store.deleteTransaction(transaction) }
}

public struct InMemoryBudgetRepository: BudgetRepository {
    private let store: InMemoryLedgerStore

    public init(store: InMemoryLedgerStore) {
        self.store = store
    }

    public func budgets() -> AsyncThrowingStream<[Budget], any Error> { store.budgetStream() }
    public func save(_ budget: Budget) throws { try store.saveBudget(budget) }
}

public struct InMemoryRecurringRuleRepository: RecurringRuleRepository {
    private let store: InMemoryLedgerStore

    public init(store: InMemoryLedgerStore) {
        self.store = store
    }

    public func rules() -> AsyncThrowingStream<[RecurringRule], any Error> { store.ruleStream() }
    public func add(_ rule: RecurringRule) throws { try store.addRule(rule) }

    public func update(_ rule: RecurringRule, replacing old: RecurringRule) throws {
        try store.updateRule(rule, replacing: old)
    }

    public func stop(_ id: RecurringRule.ID, at date: Date) throws { try store.stopRule(id, at: date) }

    public func record(_ day: DayKey, of rule: RecurringRule, createdBy user: UserID, at date: Date) throws {
        try store.recordOccurrence(day, of: rule, createdBy: user, at: date)
    }
}

extension LedgerRepositories {
    /// Fakes that share `store`, so transaction writes are reflected in wallet balances.
    public static func inMemory(store: InMemoryLedgerStore = InMemoryLedgerStore()) -> LedgerRepositories {
        LedgerRepositories(
            wallets: InMemoryWalletRepository(store: store),
            categories: InMemoryCategoryRepository(store: store),
            transactions: InMemoryTransactionRepository(store: store),
            budgets: InMemoryBudgetRepository(store: store),
            recurringRules: InMemoryRecurringRuleRepository(store: store)
        )
    }
}
