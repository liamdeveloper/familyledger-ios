import Foundation

/// An income or expense entry. Named `LedgerTransaction` to avoid clashing with `SwiftUI.Transaction`.
public struct LedgerTransaction: Identifiable, Hashable, Sendable {
    public typealias ID = Identifier<LedgerTransaction>

    public let id: ID
    /// Always positive; the direction comes from `kind`.
    public var amount: Money
    public var kind: TransactionKind
    public var walletId: Wallet.ID
    public var categoryId: Category.ID
    /// When the money was actually spent or received, as chosen by the user. Editable,
    /// and may be earlier than `createdAt` (e.g. spent on Sunday, logged on Tuesday).
    /// Lists, reports and `monthKey` are based on this date, never on `createdAt`.
    public var date: Date
    public var note: String
    /// The day of the recurring rule it was recorded for, or `nil` if the user added it. It stays when
    /// the transaction is edited, also when it gets another date.
    public let occurrence: RecurringOccurrence?
    public let createdBy: UserID
    public let createdAt: Date
    public var updatedAt: Date

    public init(
        id: ID = .random(),
        amount: Money,
        kind: TransactionKind,
        walletId: Wallet.ID,
        categoryId: Category.ID,
        date: Date,
        note: String = "",
        occurrence: RecurringOccurrence? = nil,
        createdBy: UserID,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.amount = amount
        self.kind = kind
        self.walletId = walletId
        self.categoryId = categoryId
        self.date = date
        self.note = note
        self.occurrence = occurrence
        self.createdBy = createdBy
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

extension Sequence<LedgerTransaction> {
    /// The order `TransactionRepository` promises: newest date first. Transactions with the
    /// same date show the last one added first, then go by ID so the order never changes.
    public func sortedNewestFirst() -> [LedgerTransaction] {
        sorted { ($0.date, $0.createdAt, $0.id.rawValue) > ($1.date, $1.createdAt, $1.id.rawValue) }
    }
}
