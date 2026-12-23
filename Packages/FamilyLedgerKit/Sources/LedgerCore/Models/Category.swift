import Foundation

public struct Category: Identifiable, Hashable, Sendable {
    public typealias ID = Identifier<Category>

    public let id: ID
    public var name: String
    public var kind: TransactionKind
    /// An `IconCode` raw value, or a code only a newer app knows.
    public var icon: String
    /// `#RRGGBB`.
    public var colorHex: String
    public var isDefault: Bool
    /// Hidden from pickers. Hiding a parent also hides its children: see `CategoryTree`.
    public var isArchived: Bool
    /// The category this one belongs to, or `nil` at the top level. There are only two levels;
    /// `CategoryTree` decides what happens to stored data that breaks that rule.
    public var parentId: ID?

    public init(
        id: ID = .random(),
        name: String,
        kind: TransactionKind,
        icon: String,
        colorHex: String,
        isDefault: Bool = false,
        isArchived: Bool = false,
        parentId: ID? = nil
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.icon = icon
        self.colorHex = colorHex
        self.isDefault = isDefault
        self.isArchived = isArchived
        self.parentId = parentId
    }
}

extension Sequence<Category> {
    /// The order `CategoryRepository` promises: by name as a person would sort it, then by ID.
    public func sortedByName() -> [Category] {
        sorted { lhs, rhs in
            switch lhs.name.localizedStandardCompare(rhs.name) {
            case .orderedAscending: true
            case .orderedDescending: false
            case .orderedSame: lhs.id.rawValue < rhs.id.rawValue
            }
        }
    }
}
