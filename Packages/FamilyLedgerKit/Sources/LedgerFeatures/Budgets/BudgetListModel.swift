import Foundation
import LedgerCore
import Observation
import os

/// The limits of one month by category, and what was spent of them.
///
/// The budgets of all months arrive together, so the limits of another month show at once. The
/// transactions are loaded by month; until they are here, nothing is said about the spending.
@MainActor @Observable
final class BudgetListModel {
    struct Row: Identifiable, Equatable {
        let category: LedgerCore.Category
        let isChild: Bool
        /// `nil` for a parent that is only here because one of its children has a budget.
        let limit: Money?
        /// `nil` without a limit, and until the transactions of the month are here.
        let progress: SpendingProgress?

        var id: LedgerCore.Category.ID { category.id }
    }

    private var monthSelection: MonthSelection
    private(set) var resolver = BudgetResolver([])
    private(set) var categories: [LedgerCore.Category] = []
    private var transactions: [LedgerTransaction] = []
    /// The month `transactions` belong to; differs from `month` until the new month loads.
    private var loadedMonth: MonthKey?
    private var hasLoadedBudgets = false
    private var hasLoadedCategories = false
    // One for each stream: they restart together, and one would clear the failure of another.
    private var budgetsFailed = false
    private var categoriesFailed = false
    /// The month whose transactions could not be loaded.
    private var failedMonth: MonthKey?
    /// Changes to make the view load everything again.
    private(set) var attempt = 0

    @ObservationIgnored let repositories: LedgerRepositories
    @ObservationIgnored let calendar: Calendar
    @ObservationIgnored private let logger = Logger(subsystem: "FamilyLedger", category: "BudgetList")

    init(repositories: LedgerRepositories, calendar: Calendar = .ledger, now: Date = .now) {
        self.repositories = repositories
        self.calendar = calendar
        monthSelection = MonthSelection(now: now, calendar: calendar)
    }

    var month: MonthKey { monthSelection.month }

    /// Also when a stream fails later: it never restarts by itself, so the numbers would get old.
    var loadFailed: Bool { budgetsFailed || categoriesFailed || failedMonth == month }

    /// What the transactions depend on, unlike the budgets and the categories.
    var transactionsLoad: MonthLoad { MonthLoad(month: month, attempt: attempt) }

    /// The budgets and the categories arrive in any order. Until both are here a budget has no
    /// name, and the form would offer categories that already have one. Does not wait for the
    /// transactions.
    var hasLoaded: Bool { hasLoadedBudgets && hasLoadedCategories && !loadFailed }

    /// Expense categories with a limit in `month`, hidden ones included, children below their parent.
    var rows: [Row] {
        let limits = resolver.limits(in: month)
        let tree = CategoryTree(categories)
        let progress = loadedMonth == month
            ? MonthlyBudgets(limits: limits, transactions: transactions, categories: categories).progress
            : [:]
        return categories
            .filter { $0.kind == .expense && tree.parent(of: $0) == nil }
            .flatMap { category -> [Row] in
                let children = tree.children(of: category).compactMap { child in
                    limits[child.id].map { Row(category: child, isChild: true, limit: $0, progress: progress[child.id]) }
                }
                let limit = limits[category.id]
                guard limit != nil || !children.isEmpty else { return [] }
                return [Row(category: category, isChild: false, limit: limit, progress: progress[category.id])] + children
            }
    }

    func showPreviousMonth() { monthSelection.showPrevious() }
    func showNextMonth() { monthSelection.showNext() }
    func showCurrentMonth(now: Date = .now) { monthSelection = MonthSelection(now: now, calendar: calendar) }
    func followCurrentMonth(now: Date = .now) { monthSelection.followCurrent(now: now, calendar: calendar) }

    func reload() { attempt += 1 }

    /// Follows the transactions of `month`. The view restarts it whenever `month` changes.
    func observeTransactions() async {
        let month = month
        failedMonth = nil
        do {
            for try await transactions in repositories.transactions.transactions(in: month) {
                // A late value from the previous month must not replace the new month's transactions.
                guard month == self.month else { break }
                self.transactions = transactions
                loadedMonth = month
            }
        } catch is CancellationError {
            // The month changed or the view went away.
        } catch {
            logger.error("Transaction stream failed: \(error.localizedDescription, privacy: .public)")
            // A late failure of the previous month says nothing about the new one.
            if month == self.month { failedMonth = month }
        }
    }

    func observeBudgets() async {
        budgetsFailed = false
        do {
            for try await budgets in repositories.budgets.budgets() {
                resolver = BudgetResolver(budgets)
                hasLoadedBudgets = true
            }
        } catch is CancellationError {
            // The view went away.
        } catch {
            logger.error("Budget stream failed: \(error.localizedDescription, privacy: .public)")
            budgetsFailed = true
        }
    }

    func observeCategories() async {
        categoriesFailed = false
        do {
            for try await categories in repositories.categories.categories() {
                self.categories = categories
                hasLoadedCategories = true
            }
        } catch is CancellationError {
            // The view went away.
        } catch {
            logger.error("Category stream failed: \(error.localizedDescription, privacy: .public)")
            categoriesFailed = true
        }
    }
}

extension BudgetListModel.Row {
    /// The whole row as one sentence for VoiceOver.
    var spokenText: String {
        guard let limit else {
            return [category.name, String(localized: "No limit", bundle: .module)].joined(separator: ", ")
        }
        var parts = [category.name, String(localized: "limit \(limit.formatted())", bundle: .module)]
        if let progress {
            parts.append(String(localized: "spent \(progress.percent)%: \(progress.spent.formatted())", bundle: .module))
            parts.append(progress.leftText)
            if progress.level == .warning {
                parts.append(String(localized: "close to the limit", bundle: .module))
            } else if progress.left == .zero {
                parts.append(String(localized: "limit reached", bundle: .module))
            }
        }
        return parts.joined(separator: ", ")
    }
}

extension SpendingProgress {
    /// What is left, or by how much the limit is exceeded.
    var leftText: String {
        left < .zero
            ? String(localized: "\((-left).formatted()) over", bundle: .module)
            : String(localized: "\(left.formatted()) left", bundle: .module)
    }
}
