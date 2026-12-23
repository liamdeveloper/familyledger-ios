import LedgerCore
import Observation
import os

/// Categories of one kind (expense or income) at a time, split into visible and hidden.
@MainActor @Observable
final class CategoryListModel {
    var kind: TransactionKind = .expense
    private(set) var categories: [LedgerCore.Category] = []
    private(set) var hasLoaded = false
    private(set) var loadFailed = false
    var writeFailed = false

    @ObservationIgnored private let repository: any CategoryRepository
    @ObservationIgnored private let logger = Logger(subsystem: "FamilyLedger", category: "CategoryList")

    init(repository: any CategoryRepository) {
        self.repository = repository
    }

    /// Already sorted by name: the repository promises that order.
    var visibleGroups: [CategoryTree.Group] { CategoryTree(categories).visibleGroups(of: kind) }
    var hiddenGroups: [CategoryTree.Group] { CategoryTree(categories).hiddenGroups(of: kind) }

    func observe() async {
        loadFailed = false
        do {
            for try await categories in repository.categories() {
                self.categories = categories
                hasLoaded = true
            }
        } catch {
            logger.error("Category stream failed: \(error.localizedDescription, privacy: .public)")
            loadFailed = true
        }
    }

    /// Hidden categories, and the children of hidden parents, disappear from the transaction form; past transactions keep them.
    func setArchived(_ isArchived: Bool, for category: LedgerCore.Category) {
        var updated = category
        updated.isArchived = isArchived
        do {
            try repository.update(updated)
        } catch {
            logger.error("Archiving category failed: \(error.localizedDescription, privacy: .public)")
            writeFailed = true
        }
    }
}
