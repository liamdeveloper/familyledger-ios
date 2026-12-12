import Foundation

/// The owner of all user data. Version 1 has one member, but every path is scoped
/// to a household so family sharing can be added later.
public struct Household: Identifiable, Hashable, Sendable {
    public typealias ID = Identifier<Household>

    public let id: ID
    public var name: String
    public var ownerId: UserID
    public var memberIds: [UserID]
    public var currencyCode: String
    public let createdAt: Date

    public init(
        id: ID = .random(),
        name: String,
        ownerId: UserID,
        memberIds: [UserID],
        currencyCode: String = "VND",
        createdAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.ownerId = ownerId
        self.memberIds = memberIds
        self.currencyCode = currencyCode
        self.createdAt = createdAt
    }
}
