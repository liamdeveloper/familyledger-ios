import Foundation
import LedgerCore
import Observation
import os

/// The form to set, change or remove the budget of a category from a month on.
@MainActor @Observable
final class BudgetEditorModel {
    enum Mode {
        case create
        /// A category that has a limit in the month of the form.
        case edit(LedgerCore.Category.ID)
    }

    /// Fixed when editing.
    var categoryId: LedgerCore.Category.ID?
    var limitText: String

    @ObservationIgnored let mode: Mode
    /// The month on screen when the form opened. It stays, even if a new month begins meanwhile.
    @ObservationIgnored let month: MonthKey
    /// Visible expense categories.
    @ObservationIgnored let categoryGroups: [CategoryTree.Group]
    /// They have a limit in `month` already.
    @ObservationIgnored let unavailableCategories: Set<LedgerCore.Category.ID>
    /// The limit being edited. It can come from an earlier month.
    @ObservationIgnored private let currentLimit: Money?
    @ObservationIgnored private let categories: [LedgerCore.Category]
    @ObservationIgnored private let resolver: BudgetResolver
    /// A quick second tap on Save or Remove while the form closes must not write again.
    @ObservationIgnored private var hasSaved = false
    @ObservationIgnored private let repository: any BudgetRepository
    @ObservationIgnored private let logger = Logger(subsystem: "FamilyLedger", category: "BudgetEditor")

    /// - Parameters:
    ///   - resolver: Holds all stored budgets.
    ///   - categories: All categories, hidden ones included.
    init(
        mode: Mode, month: MonthKey, resolver: BudgetResolver, categories: [LedgerCore.Category],
        repository: any BudgetRepository
    ) {
        self.mode = mode
        self.month = month
        self.resolver = resolver
        self.categories = categories
        self.repository = repository
        categoryGroups = CategoryTree(categories).visibleGroups(of: .expense)
        let limits = resolver.limits(in: month)
        unavailableCategories = Set(limits.keys)
        switch mode {
        case .create:
            categoryId = nil
            currentLimit = nil
        case .edit(let id):
            categoryId = id
            currentLimit = limits[id]
        }
        limitText = currentLimit.map(MoneyInput.editingText) ?? ""
    }

    var isNew: Bool {
        if case .create = mode { true } else { false }
    }

    var limit: Money? {
        guard let limit = MoneyInput.parse(limitText, allowsNegative: false), limit.isPositive else { return nil }
        return limit
    }

    var selectedCategory: LedgerCore.Category? { categories.first { $0.id == categoryId } }

    var selectedParent: LedgerCore.Category? {
        selectedCategory.flatMap { CategoryTree(categories).parent(of: $0) }
    }

    /// The month in which another budget of the chosen category takes over. Saving or
    /// removing does not touch it.
    var nextChange: MonthKey? { categoryId.flatMap { resolver.nextChange(of: $0, after: month) } }

    /// The budget is removed in the month of `nextChange`, so that month has no limit to keep.
    var isRemovedAtNextChange: Bool {
        guard let categoryId, let nextChange else { return false }
        return resolver.limits(in: nextChange)[categoryId] == nil
    }

    var canSave: Bool { categoryId != nil && limit != nil }

    /// Saves to the local cache; it never waits for the server. Once saved or removed, further
    /// calls do nothing. An unchanged limit writes nothing either: a budget of this month would
    /// hide a change that another device makes to an earlier one.
    /// - Returns: `false` if the form is invalid or the repository rejected the write.
    func save() -> Bool {
        guard !hasSaved else { return true }
        guard let categoryId, let limit else { return false }
        guard limit != currentLimit else {
            hasSaved = true
            return true
        }
        return write(Budget(categoryId: categoryId, month: month, limit: limit))
    }

    /// Ends the budget from `month` on; earlier months keep their limit. Works like `save()`.
    /// - Returns: `false` if there is no budget to remove or the repository rejected the write.
    func remove() -> Bool {
        guard !hasSaved else { return true }
        guard let categoryId, let currentLimit else { return false }
        return write(Budget(categoryId: categoryId, month: month, limit: currentLimit, isRemoved: true))
    }

    private func write(_ budget: Budget) -> Bool {
        do {
            try repository.save(budget)
            hasSaved = true
            return true
        } catch {
            logger.error("Saving budget failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}
