/// Budgets of one household. Writes follow the same offline rules as `WalletRepository`.
public protocol BudgetRepository: Sendable {
    /// Emits the budgets of all months in any order, removed ones included, then again after
    /// every change.
    func budgets() -> AsyncThrowingStream<[Budget], any Error>

    /// Creates the budget of its category and month, or replaces it. Budgets are never deleted:
    /// save one with `isRemoved` to end the budget.
    func save(_ budget: Budget) throws
}
