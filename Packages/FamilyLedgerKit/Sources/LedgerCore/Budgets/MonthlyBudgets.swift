/// What was spent of every budget in one month.
///
/// The Android app must compute the same numbers: `budget-progress.json` is the specification.
public struct MonthlyBudgets: Equatable, Sendable {
    /// Of the expense categories with a limit, hidden ones included. A parent and its child are
    /// separate budgets: an expense in the child counts for both.
    public let progress: [Category.ID: SpendingProgress]

    /// - Parameters:
    ///   - limits: Those of the month, from `BudgetResolver`.
    ///   - transactions: Those stored with the `monthKey` of the month. Income is ignored.
    ///   - categories: Archived ones included.
    public init(limits: [Category.ID: Money], transactions: [LedgerTransaction], categories: [Category]) {
        let spent = MonthlyReport.totals(of: .expense, transactions: transactions, categories: categories)
        var progress: [Category.ID: SpendingProgress] = [:]
        for category in categories where category.kind == .expense {
            guard let limit = limits[category.id] else { continue }
            progress[category.id] = SpendingProgress(spent: spent[category.id] ?? .zero, of: limit)
        }
        self.progress = progress
    }

    /// The number of budgets of which nothing is left.
    public var exceededCount: Int { progress.values.count { $0.level == .exceeded } }
}
