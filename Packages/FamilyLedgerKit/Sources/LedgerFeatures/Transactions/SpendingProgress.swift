import LedgerCore

/// How much of a month's income has been spent, for the bar at the top of the transaction list.
struct SpendingProgress: Equatable {
    enum Level: Equatable {
        case normal
        /// At least 80% is spent.
        case warning
        /// Nothing is left, or more was spent than came in.
        case exceeded
    }

    /// Whole percent, rounded down, so 100 is reached only when all income is spent.
    let percent: Int64
    let level: Level

    /// `nil` without income: there is nothing to compare the spending with.
    init?(_ summary: MonthSummary) {
        guard summary.income.isPositive else { return nil }
        let income = summary.income.minorUnits
        let expense = summary.expense.minorUnits
        let (scaled, overflow) = expense.multipliedReportingOverflow(by: 100)
        percent = overflow ? expense / max(income / 100, 1) : scaled / income
        level = switch percent {
        case ..<80: .normal
        case ..<100: .warning
        default: .exceeded
        }
    }
}
