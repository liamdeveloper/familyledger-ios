import Foundation
import LedgerCore
import Observation
import os

/// The form to set the budget of a category from a month on.
@MainActor @Observable
final class BudgetEditorModel {
    var categoryId: LedgerCore.Category.ID?
    var limitText = ""

    /// The month on screen when the form opened. It stays, even if a new month begins meanwhile.
    @ObservationIgnored let month: MonthKey
    /// Visible expense categories.
    @ObservationIgnored let categoryGroups: [CategoryTree.Group]
    /// They have a limit in `month` already.
    @ObservationIgnored let unavailableCategories: Set<LedgerCore.Category.ID>
    @ObservationIgnored private let categories: [LedgerCore.Category]
    @ObservationIgnored private let resolver: BudgetResolver
    /// A quick second tap on Save while the form closes must not write again.
    @ObservationIgnored private var hasSaved = false
    @ObservationIgnored private let repository: any BudgetRepository
    @ObservationIgnored private let logger = Logger(subsystem: "FamilyLedger", category: "BudgetEditor")

    /// - Parameters:
    ///   - resolver: Holds all stored budgets.
    ///   - categories: All categories, hidden ones included.
    init(month: MonthKey, resolver: BudgetResolver, categories: [LedgerCore.Category], repository: any BudgetRepository) {
        self.month = month
        self.resolver = resolver
        self.categories = categories
        self.repository = repository
        categoryGroups = CategoryTree(categories).visibleGroups(of: .expense)
        unavailableCategories = Set(resolver.limits(in: month).keys)
    }

    var limit: Money? {
        guard let limit = MoneyInput.parse(limitText, allowsNegative: false), limit.isPositive else { return nil }
        return limit
    }

    var selectedCategory: LedgerCore.Category? { categories.first { $0.id == categoryId } }

    var selectedParent: LedgerCore.Category? {
        selectedCategory.flatMap { CategoryTree(categories).parent(of: $0) }
    }

    /// The month in which another budget of the chosen category takes over. Saving does not touch it.
    var nextChange: MonthKey? { categoryId.flatMap { resolver.nextChange(of: $0, after: month) } }

    var canSave: Bool { categoryId != nil && limit != nil }

    /// Saves to the local cache; it never waits for the server. Once saved, further calls do nothing.
    /// - Returns: `false` if the form is invalid or the repository rejected the write.
    func save() -> Bool {
        guard !hasSaved else { return true }
        guard let categoryId, let limit else { return false }
        do {
            try repository.save(Budget(categoryId: categoryId, month: month, limit: limit))
            hasSaved = true
            return true
        } catch {
            logger.error("Saving budget failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}
