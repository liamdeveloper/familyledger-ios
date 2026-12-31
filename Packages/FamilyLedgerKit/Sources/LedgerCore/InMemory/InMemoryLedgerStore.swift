import Foundation
import Synchronization

/// Shared in-memory state for the fake repositories, used by tests and SwiftUI previews.
///
/// Transaction writes update wallet totals through `BalanceDelta`, like the Firestore
/// implementation does, so view model tests can assert on balances.
public final class InMemoryLedgerStore: Sendable {
    private typealias WalletContinuation = AsyncThrowingStream<[Wallet], any Error>.Continuation
    private typealias CategoryContinuation = AsyncThrowingStream<[Category], any Error>.Continuation
    private typealias TransactionContinuation = AsyncThrowingStream<[LedgerTransaction], any Error>.Continuation
    private typealias BudgetContinuation = AsyncThrowingStream<[Budget], any Error>.Continuation
    private typealias RuleContinuation = AsyncThrowingStream<[RecurringRule], any Error>.Continuation

    private struct State {
        var wallets: [Wallet.ID: Wallet] = [:]
        var categories: [Category.ID: Category] = [:]
        var transactions: [LedgerTransaction.ID: LedgerTransaction] = [:]
        var budgets: [Budget.ID: Budget] = [:]
        var rules: [RecurringRule.ID: RecurringRule] = [:]

        var walletObservers: [UUID: WalletContinuation] = [:]
        var categoryObservers: [UUID: CategoryContinuation] = [:]
        var transactionObservers: [UUID: (month: MonthKey, continuation: TransactionContinuation)] = [:]
        var budgetObservers: [UUID: BudgetContinuation] = [:]
        var ruleObservers: [UUID: RuleContinuation] = [:]
    }

    private let state: Mutex<State>
    private let calendar: Calendar

    public init(
        wallets: [Wallet] = [],
        categories: [Category] = [],
        transactions: [LedgerTransaction] = [],
        budgets: [Budget] = [],
        rules: [RecurringRule] = [],
        calendar: Calendar = .ledger
    ) {
        var initial = State()
        for wallet in wallets { initial.wallets[wallet.id] = wallet }
        for category in categories { initial.categories[category.id] = category }
        for transaction in transactions { initial.transactions[transaction.id] = transaction }
        for budget in budgets { initial.budgets[budget.id] = budget }
        for rule in rules { initial.rules[rule.id] = rule }
        self.state = Mutex(initial)
        self.calendar = calendar
    }

    // MARK: Wallets

    func walletStream() -> AsyncThrowingStream<[Wallet], any Error> {
        let (stream, continuation) = AsyncThrowingStream<[Wallet], any Error>.makeStream()
        let id = UUID()
        let snapshot = state.withLock { state in
            state.walletObservers[id] = continuation
            return Self.sortedWallets(state)
        }
        continuation.onTermination = { [weak self] _ in
            self?.state.withLock { _ = $0.walletObservers.removeValue(forKey: id) }
        }
        continuation.yield(snapshot)
        return stream
    }

    func addWallet(_ wallet: Wallet) {
        var wallet = wallet
        wallet.transactionsTotal = .zero
        mutate { $0.wallets[wallet.id] = wallet }
    }

    func updateWallet(_ wallet: Wallet) throws {
        try mutate { state in
            guard let stored = state.wallets[wallet.id] else { throw LedgerError.notFound }
            var updated = wallet
            updated.transactionsTotal = stored.transactionsTotal
            state.wallets[wallet.id] = updated
        }
    }

    // MARK: Categories

    func categoryStream() -> AsyncThrowingStream<[Category], any Error> {
        let (stream, continuation) = AsyncThrowingStream<[Category], any Error>.makeStream()
        let id = UUID()
        let snapshot = state.withLock { state in
            state.categoryObservers[id] = continuation
            return Self.sortedCategories(state)
        }
        continuation.onTermination = { [weak self] _ in
            self?.state.withLock { _ = $0.categoryObservers.removeValue(forKey: id) }
        }
        continuation.yield(snapshot)
        return stream
    }

    func addCategory(_ category: Category) {
        mutate { $0.categories[category.id] = category }
    }

    func updateCategory(_ category: Category) throws {
        try mutate { state in
            guard state.categories[category.id] != nil else { throw LedgerError.notFound }
            state.categories[category.id] = category
        }
    }

    // MARK: Transactions

    func transactionStream(in month: MonthKey) -> AsyncThrowingStream<[LedgerTransaction], any Error> {
        let (stream, continuation) = AsyncThrowingStream<[LedgerTransaction], any Error>.makeStream()
        let id = UUID()
        let snapshot = state.withLock { state in
            state.transactionObservers[id] = (month, continuation)
            return sortedTransactions(state, in: month)
        }
        continuation.onTermination = { [weak self] _ in
            self?.state.withLock { _ = $0.transactionObservers.removeValue(forKey: id) }
        }
        continuation.yield(snapshot)
        return stream
    }

    func addTransaction(_ transaction: LedgerTransaction) throws {
        guard transaction.amount.isPositive else { throw LedgerError.nonPositiveAmount }
        try mutate { state in
            try Self.applyBalanceChanges(from: nil, to: transaction, in: &state)
            state.transactions[transaction.id] = transaction
        }
    }

    func updateTransaction(_ transaction: LedgerTransaction, replacing old: LedgerTransaction) throws {
        guard transaction.amount.isPositive else { throw LedgerError.nonPositiveAmount }
        try mutate { state in
            guard state.transactions[transaction.id] != nil else { throw LedgerError.notFound }
            try Self.applyBalanceChanges(from: old, to: transaction, in: &state)
            state.transactions[transaction.id] = transaction
        }
    }

    func deleteTransaction(_ transaction: LedgerTransaction) throws {
        try mutate { state in
            guard state.transactions[transaction.id] != nil else { throw LedgerError.notFound }
            try Self.applyBalanceChanges(from: transaction, to: nil, in: &state)
            state.transactions[transaction.id] = nil
        }
    }

    // MARK: Budgets

    func budgetStream() -> AsyncThrowingStream<[Budget], any Error> {
        let (stream, continuation) = AsyncThrowingStream<[Budget], any Error>.makeStream()
        let id = UUID()
        let snapshot = state.withLock { state in
            state.budgetObservers[id] = continuation
            return Array(state.budgets.values)
        }
        continuation.onTermination = { [weak self] _ in
            self?.state.withLock { _ = $0.budgetObservers.removeValue(forKey: id) }
        }
        continuation.yield(snapshot)
        return stream
    }

    func saveBudget(_ budget: Budget) throws {
        guard budget.limit.isPositive else { throw LedgerError.nonPositiveAmount }
        mutate { $0.budgets[budget.id] = budget }
    }

    // MARK: Recurring rules

    func ruleStream() -> AsyncThrowingStream<[RecurringRule], any Error> {
        let (stream, continuation) = AsyncThrowingStream<[RecurringRule], any Error>.makeStream()
        let id = UUID()
        let snapshot = state.withLock { state in
            state.ruleObservers[id] = continuation
            return Array(state.rules.values)
        }
        continuation.onTermination = { [weak self] _ in
            self?.state.withLock { _ = $0.ruleObservers.removeValue(forKey: id) }
        }
        continuation.yield(snapshot)
        return stream
    }

    func addRule(_ rule: RecurringRule) throws {
        guard rule.amount.isPositive else { throw LedgerError.nonPositiveAmount }
        var rule = rule
        rule.lastOccurrence = nil
        mutate { [rule] in $0.rules[rule.id] = rule }
    }

    func updateRule(_ rule: RecurringRule, replacing old: RecurringRule) throws {
        guard rule.amount.isPositive else { throw LedgerError.nonPositiveAmount }
        try mutate { state in
            guard var stored = state.rules[rule.id] else { throw LedgerError.notFound }
            func copyIfChanged<Value: Equatable>(_ field: WritableKeyPath<RecurringRule, Value>) {
                if rule[keyPath: field] != old[keyPath: field] { stored[keyPath: field] = rule[keyPath: field] }
            }
            copyIfChanged(\.amount)
            // Together, as in Firestore: a category belongs to one kind.
            if rule.kind != old.kind || rule.categoryId != old.categoryId {
                stored.kind = rule.kind
                stored.categoryId = rule.categoryId
            }
            copyIfChanged(\.walletId)
            copyIfChanged(\.note)
            copyIfChanged(\.frequency)
            copyIfChanged(\.startDay)
            copyIfChanged(\.endDay)
            stored.updatedAt = rule.updatedAt
            state.rules[rule.id] = stored
        }
    }

    func stopRule(_ id: RecurringRule.ID, at date: Date) throws {
        try mutate { state in
            guard state.rules[id] != nil else { throw LedgerError.notFound }
            state.rules[id]?.isArchived = true
            state.rules[id]?.updatedAt = date
        }
    }

    /// Rejects a day that is not after `lastOccurrence`, as the security rules will. So a recorded
    /// transaction that was deleted does not come back either.
    func recordOccurrence(_ day: DayKey, of rule: RecurringRule, createdBy user: UserID, at date: Date) throws {
        guard rule.amount.isPositive else { throw LedgerError.nonPositiveAmount }
        let transaction = rule.transaction(on: day, createdBy: user, at: date, calendar: calendar)
        try mutate { state in
            guard let stored = state.rules[rule.id] else { throw LedgerError.notFound }
            if let last = stored.lastOccurrence, day <= last { throw LedgerError.alreadyRecorded }
            guard state.transactions[transaction.id] == nil else { throw LedgerError.alreadyRecorded }
            try Self.applyBalanceChanges(from: nil, to: transaction, in: &state)
            state.transactions[transaction.id] = transaction
            state.rules[rule.id]?.lastOccurrence = day
        }
    }

    // MARK: Helpers

    /// Validates every affected wallet before changing any, so a failed write changes nothing.
    private static func applyBalanceChanges(
        from old: LedgerTransaction?,
        to new: LedgerTransaction?,
        in state: inout State
    ) throws {
        let changes = BalanceDelta.changes(from: old, to: new)
        guard changes.keys.allSatisfy({ state.wallets[$0] != nil }) else { throw LedgerError.notFound }
        for (walletId, delta) in changes {
            state.wallets[walletId]?.transactionsTotal += delta
        }
    }

    /// Applies `change` under the lock, then notifies observers outside it.
    private func mutate<E: Error>(_ change: (inout State) throws(E) -> Void) throws(E) {
        let notifications = try state.withLock { (state: inout State) throws(E) -> [@Sendable () -> Void] in
            try change(&state)
            return pendingNotifications(state)
        }
        for notify in notifications { notify() }
    }

    private func pendingNotifications(_ state: State) -> [@Sendable () -> Void] {
        var notifications: [@Sendable () -> Void] = []
        let wallets = Self.sortedWallets(state)
        for continuation in state.walletObservers.values {
            notifications.append { continuation.yield(wallets) }
        }
        let categories = Self.sortedCategories(state)
        for continuation in state.categoryObservers.values {
            notifications.append { continuation.yield(categories) }
        }
        for observer in state.transactionObservers.values {
            let transactions = sortedTransactions(state, in: observer.month)
            notifications.append { observer.continuation.yield(transactions) }
        }
        let budgets = Array(state.budgets.values)
        for continuation in state.budgetObservers.values {
            notifications.append { continuation.yield(budgets) }
        }
        let rules = Array(state.rules.values)
        for continuation in state.ruleObservers.values {
            notifications.append { continuation.yield(rules) }
        }
        return notifications
    }

    private static func sortedWallets(_ state: State) -> [Wallet] {
        state.wallets.values.sorted { ($0.createdAt, $0.id.rawValue) < ($1.createdAt, $1.id.rawValue) }
    }

    private static func sortedCategories(_ state: State) -> [Category] {
        state.categories.values.sortedByName()
    }

    private func sortedTransactions(_ state: State, in month: MonthKey) -> [LedgerTransaction] {
        state.transactions.values
            .filter { MonthKey(date: $0.date, calendar: calendar) == month }
            .sortedNewestFirst()
    }
}
