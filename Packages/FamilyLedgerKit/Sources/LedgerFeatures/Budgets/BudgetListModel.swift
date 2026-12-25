import Foundation
import LedgerCore
import Observation
import os

/// The limits of one month by category.
///
/// The budgets of all months arrive together, so changing the month loads nothing and can never
/// show the limits of another month.
@MainActor @Observable
final class BudgetListModel {
    struct Row: Identifiable, Equatable {
        let category: LedgerCore.Category
        let isChild: Bool
        /// `nil` for a parent that is only here because one of its children has a budget.
        let limit: Money?

        var id: LedgerCore.Category.ID { category.id }
    }

    private var monthSelection: MonthSelection
    private(set) var resolver = BudgetResolver([])
    private(set) var categories: [LedgerCore.Category] = []
    private var hasLoadedBudgets = false
    private var hasLoadedCategories = false
    // Two flags: both streams restart together, and one would clear the failure of the other.
    private var budgetsFailed = false
    private var categoriesFailed = false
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

    /// Also when a stream fails later: it never restarts by itself, so the limits would get old.
    var loadFailed: Bool { budgetsFailed || categoriesFailed }

    /// The budgets and the categories arrive in any order. Until both are here a budget has no
    /// name, and the form would offer categories that already have one.
    var hasLoaded: Bool { hasLoadedBudgets && hasLoadedCategories && !loadFailed }

    /// Expense categories with a limit in `month`, hidden ones included, children below their parent.
    var rows: [Row] {
        let limits = resolver.limits(in: month)
        let tree = CategoryTree(categories)
        return categories
            .filter { $0.kind == .expense && tree.parent(of: $0) == nil }
            .flatMap { category -> [Row] in
                let children = tree.children(of: category).compactMap { child in
                    limits[child.id].map { Row(category: child, isChild: true, limit: $0) }
                }
                let limit = limits[category.id]
                guard limit != nil || !children.isEmpty else { return [] }
                return [Row(category: category, isChild: false, limit: limit)] + children
            }
    }

    func showPreviousMonth() { monthSelection.showPrevious() }
    func showNextMonth() { monthSelection.showNext() }
    func followCurrentMonth(now: Date = .now) { monthSelection.followCurrent(now: now, calendar: calendar) }

    func reload() { attempt += 1 }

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
