import Testing
@testable import LedgerCore

struct CategoryTreeTests {
    private static func category(
        _ id: String, kind: TransactionKind = .expense, parent: String? = nil, isArchived: Bool = false
    ) -> LedgerCore.Category {
        LedgerCore.Category(
            id: .init(rawValue: id), name: id, kind: kind, icon: "bag", colorHex: "#FF2D55",
            isArchived: isArchived, parentId: parent.map(LedgerCore.Category.ID.init(rawValue:))
        )
    }

    /// `parent: child child` per group, which is easier to read in a failure than whole models.
    private func outline(_ groups: [CategoryTree.Group]) -> [String] {
        groups.map { ([$0.category.name + ":"] + $0.children.map(\.name)).joined(separator: " ") }
    }

    @Test func groupsChildrenUnderTheirParentKeepingOrder() {
        let tree = CategoryTree([
            Self.category("beauty", parent: "shopping"), Self.category("food"),
            Self.category("household", parent: "shopping"), Self.category("salary", kind: .income),
            Self.category("shopping"),
        ])

        #expect(outline(tree.visibleGroups(of: .expense)) == ["food:", "shopping: beauty household"])
        #expect(outline(tree.visibleGroups(of: .income)) == ["salary:"])
        #expect(tree.hiddenGroups(of: .expense).isEmpty)
    }

    @Test func hidingAParentHidesItsChildrenAndShowingItRestoresOnlyThoseVisibleBefore() {
        var shopping = Self.category("shopping", isArchived: true)
        let beauty = Self.category("beauty", parent: "shopping")
        let household = Self.category("household", parent: "shopping", isArchived: true)

        let hidden = CategoryTree([shopping, beauty, household])
        #expect(hidden.isHidden(beauty))
        #expect(hidden.visibleGroups(of: .expense).isEmpty)
        #expect(outline(hidden.hiddenGroups(of: .expense)) == ["shopping: beauty household"])

        shopping.isArchived = false
        let shown = CategoryTree([shopping, beauty, household])
        #expect(outline(shown.visibleGroups(of: .expense)) == ["shopping: beauty"])
        #expect(outline(shown.hiddenGroups(of: .expense)) == ["household:"])
    }

    @Test func keptCategoryIsIncludedEvenIfItOrItsParentIsHidden() {
        let shopping = Self.category("shopping", isArchived: true)
        let beauty = Self.category("beauty", parent: "shopping")
        let household = Self.category("household", parent: "shopping")
        let tree = CategoryTree([shopping, beauty, household])

        #expect(outline(tree.visibleGroups(of: .expense, keeping: beauty.id)) == ["beauty:"])
        #expect(outline(tree.visibleGroups(of: .expense, keeping: shopping.id)) == ["shopping:"])
    }

    @Test(arguments: [
        // The parent does not exist, has the other kind, is itself a child, or points back.
        [category("a", parent: "missing")],
        [category("a", parent: "b"), category("b", kind: .income)],
        [category("a", parent: "b"), category("b", parent: "c"), category("c")],
        [category("a", parent: "b"), category("b", parent: "a")],
        [category("a", parent: "a")],
    ])
    func invalidParentPutsTheCategoryAtTheTopLevel(categories: [LedgerCore.Category]) {
        let tree = CategoryTree(categories)

        #expect(tree.parent(of: categories[0]) == nil)
        let shown = TransactionKind.allKinds.flatMap { tree.visibleGroups(of: $0) }.flatMap(\.all)
        #expect(Set(shown.map(\.id)) == Set(categories.map(\.id)))
        #expect(shown.count == categories.count)
    }
}

private extension TransactionKind {
    static let allKinds: [TransactionKind] = [.expense, .income]
}
