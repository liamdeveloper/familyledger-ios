/// Which budgets the user has been told about on this device: each one at most once at 80% and
/// once at 100% per month, whatever happens to the spending or the limit in between.
///
/// Holds one month only, so a new month starts empty and nothing has to be cleaned up.
public struct BudgetAlertLog: Codable, Equatable, Sendable {
    /// A `MonthKey`. `nil` until something was told.
    private var month: String?
    /// The highest level told, by category ID.
    private var told: [String: SpendingProgress.Level] = [:]

    public init() {}

    /// The budgets to tell about now. They count as told from here on.
    ///
    /// A budget that went past both levels at once is told as exceeded only.
    public mutating func takeNew(from budgets: MonthlyBudgets, in month: MonthKey) -> [Category.ID: SpendingProgress] {
        let old = self.month == month.rawValue ? told : [:]
        let new = budgets.progress.filter { category, progress in
            switch progress.level {
            case .normal: false
            case .warning: old[category.rawValue] == nil
            case .exceeded: old[category.rawValue] != .exceeded
            }
        }
        guard !new.isEmpty else { return [:] }
        self.month = month.rawValue
        told = new.reduce(into: old) { $0[$1.key.rawValue] = $1.value.level }
        return new
    }
}
