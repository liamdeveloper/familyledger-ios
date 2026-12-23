import Foundation
import LedgerCore
import Observation
import os

/// The form to create a category or edit one.
@MainActor @Observable
final class CategoryEditorModel {
    enum Mode {
        case create(TransactionKind)
        case edit(LedgerCore.Category)
    }

    static let icons: [IconCode] = [
        .food, .coffee, .cart, .bag, .car, .fuel, .bus, .airplane,
        .house, .electricity, .water, .wifi, .phone, .tv, .game, .movie,
        .book, .graduation, .medical, .heart, .pet, .running, .clothes, .scissors,
        .gift, .cash, .card, .chart, .briefcase, .people,
        .tools, .sofa, .document, .other,
    ]

    /// Category colors, as stored in Firestore.
    static let colors = [
        "#FF3B30", "#FF9500", "#FFCC00", "#34C759", "#00C7BE", "#30B0C7",
        "#007AFF", "#5856D6", "#AF52DE", "#FF2D55", "#A2845E", "#8E8E93",
    ]

    var name: String
    /// The stored code. Kept as it is when this version does not know it.
    var icon: String
    var colorHex: String
    /// `nil` for a category at the top level.
    var parentId: LedgerCore.Category.ID?
    /// Fixed once the category exists: its transactions store their own kind, and an expense
    /// filed under an income category would put it in the wrong report.
    let kind: TransactionKind

    /// Categories of the same kind that this one can go under. Empty for a category that has
    /// children, because there are only two levels.
    ///
    /// Leaves out a category that is at the top level only because its stored parent is invalid:
    /// `CategoryTree` does not accept it as a parent, so the choice would be lost.
    @ObservationIgnored let availableParents: [LedgerCore.Category]
    @ObservationIgnored let hasChildren: Bool

    @ObservationIgnored let mode: Mode
    /// A quick second tap on Save while the form closes must not add the category twice.
    @ObservationIgnored private var hasSaved = false
    @ObservationIgnored private let repository: any CategoryRepository
    @ObservationIgnored private let logger = Logger(subsystem: "FamilyLedger", category: "CategoryEditor")

    /// - Parameter categories: All categories, hidden ones included.
    init(mode: Mode, categories: [LedgerCore.Category], repository: any CategoryRepository) {
        self.mode = mode
        self.repository = repository
        let tree = CategoryTree(categories)
        switch mode {
        case .create(let kind):
            self.kind = kind
            parentId = nil
            hasChildren = false
            availableParents = tree.visibleGroups(of: kind).map(\.category).filter { $0.parentId == nil }
            name = ""
            icon = Self.icons[0].rawValue
            colorHex = Self.colors[0]
        case .edit(let category):
            kind = category.kind
            name = category.name
            icon = category.icon
            colorHex = category.colorHex
            // Not the stored ID: it may point to a category that cannot be a parent.
            let parent = tree.parent(of: category)
            parentId = parent?.id
            hasChildren = !tree.children(of: category).isEmpty
            availableParents = hasChildren ? [] : tree.visibleGroups(of: category.kind, keeping: parent?.id)
                .map(\.category)
                .filter { $0.id != category.id && $0.parentId == nil }
        }
    }

    var isNew: Bool {
        if case .create = mode { true } else { false }
    }

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var canSave: Bool { !trimmedName.isEmpty }

    /// Once saved, further calls do nothing.
    /// - Returns: `false` if the form is invalid or the repository rejected the write.
    func save() -> Bool {
        guard !hasSaved else { return true }
        guard canSave else { return false }
        do {
            switch mode {
            case .create:
                try repository.add(LedgerCore.Category(name: trimmedName, kind: kind, icon: icon, colorHex: colorHex, parentId: parentId))
            case .edit(let original):
                var category = original
                category.name = trimmedName
                category.icon = icon
                category.colorHex = colorHex
                category.parentId = parentId
                try repository.update(category)
            }
            hasSaved = true
            return true
        } catch {
            logger.error("Saving category failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}
