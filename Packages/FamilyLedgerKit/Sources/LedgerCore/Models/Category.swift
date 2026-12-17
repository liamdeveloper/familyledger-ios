import Foundation

public struct Category: Identifiable, Hashable, Sendable {
    public typealias ID = Identifier<Category>

    public let id: ID
    public var name: String
    public var kind: TransactionKind
    /// SF Symbol name.
    public var icon: String
    /// `#RRGGBB`.
    public var colorHex: String
    public var isDefault: Bool
    public var isArchived: Bool

    public init(
        id: ID = .random(),
        name: String,
        kind: TransactionKind,
        icon: String,
        colorHex: String,
        isDefault: Bool = false,
        isArchived: Bool = false
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.icon = icon
        self.colorHex = colorHex
        self.isDefault = isDefault
        self.isArchived = isArchived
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
