import Foundation

public struct Wallet: Identifiable, Hashable, Sendable {
    public typealias ID = Identifier<Wallet>

    public let id: ID
    public var name: String
    /// An `IconCode` raw value, or a code only a newer app knows.
    public var icon: String
    /// The balance the user entered when creating the wallet. Editable.
    public var initialBalance: Money
    /// Sum of all signed transaction amounts in this wallet. Maintained only through
    /// atomic increments when transactions change; repositories never overwrite it.
    public var transactionsTotal: Money
    public var isArchived: Bool
    public let createdAt: Date

    public var balance: Money { initialBalance + transactionsTotal }

    public init(
        id: ID = .random(),
        name: String,
        icon: String,
        initialBalance: Money,
        transactionsTotal: Money = .zero,
        isArchived: Bool = false,
        createdAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.icon = icon
        self.initialBalance = initialBalance
        self.transactionsTotal = transactionsTotal
        self.isArchived = isArchived
        self.createdAt = createdAt
    }
}
