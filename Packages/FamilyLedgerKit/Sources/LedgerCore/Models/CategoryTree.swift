/// Arranges a flat list of categories into parents and children, and decides which are hidden.
///
/// A stored `parentId` counts only if the parent exists, has the same kind and is itself at the
/// top level. Otherwise the category is shown at the top level, so bad data (for example two
/// offline devices moving categories at once) can never make a category disappear.
public struct CategoryTree: Sendable {
    public struct Group: Identifiable, Hashable, Sendable {
        public let category: Category
        public let children: [Category]

        public var id: Category.ID { category.id }
        /// The category followed by its children.
        public var all: [Category] { [category] + children }
    }

    private let categories: [Category]
    private let byID: [Category.ID: Category]

    /// - Parameter categories: Archived ones included. Their order is kept in every result.
    public init(_ categories: [Category]) {
        self.categories = categories
        byID = Dictionary(categories.map { ($0.id, $0) }) { first, _ in first }
    }

    public func parent(of category: Category) -> Category? {
        guard let parentId = category.parentId, let parent = byID[parentId],
              parent.parentId == nil, parent.kind == category.kind
        else { return nil }
        return parent
    }

    /// All children, hidden ones included.
    public func children(of category: Category) -> [Category] {
        categories.filter { parent(of: $0)?.id == category.id }
    }

    /// Hidden itself, or through its parent. Children keep their own `isArchived`, so showing the
    /// parent again brings back exactly the children that were visible before.
    public func isHidden(_ category: Category) -> Bool {
        category.isArchived || parent(of: category)?.isArchived == true
    }

    /// Visible categories of `kind`, grouped.
    /// - Parameter keptID: A category to include even if hidden, such as the one an old
    ///   transaction uses. If its parent is hidden, it gets a group of its own.
    public func visibleGroups(of kind: TransactionKind, keeping keptID: Category.ID? = nil) -> [Group] {
        func isShown(_ category: Category) -> Bool { !isHidden(category) || category.id == keptID }

        return categories
            .filter { $0.kind == kind && parent(of: $0) == nil }
            .flatMap { category -> [Group] in
                let children = children(of: category).filter(isShown)
                return isShown(category)
                    ? [Group(category: category, children: children)]
                    : children.map { Group(category: $0, children: []) }
            }
    }

    /// What the user hid: each hidden parent with all its children, and each child hidden on its
    /// own under a visible parent.
    public func hiddenGroups(of kind: TransactionKind) -> [Group] {
        categories
            .filter { $0.kind == kind && $0.isArchived && parent(of: $0)?.isArchived != true }
            .map { Group(category: $0, children: children(of: $0)) }
    }
}
