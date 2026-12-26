/// Finds the budget that counts for a month: of each category, the newest one that starts in that
/// month or earlier.
///
/// The Android app must find the same limits: `budget-limits.json` is the specification.
public struct BudgetResolver: Sendable {
    /// Oldest first.
    private let budgets: [Category.ID: [Budget]]

    /// - Parameter budgets: All budgets of the household in any order, removed ones included.
    public init(_ budgets: [Budget]) {
        self.budgets = Dictionary(grouping: budgets, by: \.categoryId)
            .mapValues { $0.sorted { $0.month < $1.month } }
    }

    /// The limits of `month`. A category without one is missing.
    public func limits(in month: MonthKey) -> [Category.ID: Money] {
        budgets.compactMapValues { budgets in
            guard let budget = budgets.last(where: { $0.month <= month }), !budget.isRemoved else { return nil }
            return budget.limit
        }
    }

    /// The first month after `month` in which the category has a budget of its own, or loses it.
    /// A budget set in `month` ends there.
    public func nextChange(of category: Category.ID, after month: MonthKey) -> MonthKey? {
        budgets[category]?.first { $0.month > month }?.month
    }
}
