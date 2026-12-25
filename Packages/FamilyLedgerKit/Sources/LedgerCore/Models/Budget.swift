import Foundation

/// The most that should be spent in a category per month, from `month` on until a later budget of
/// the same category. Every change is a budget of its own, so past months keep theirs:
/// `BudgetResolver` finds the one that counts for a month.
public struct Budget: Identifiable, Hashable, Sendable {
    public typealias ID = Identifier<Budget>

    /// An expense category, at the top level or a child.
    public let categoryId: Category.ID
    /// The first month it applies to.
    public let month: MonthKey
    /// Always positive, also when removed: then it is the limit that ended.
    public var limit: Money
    /// The category has no budget from `month` on.
    public var isRemoved: Bool
    public var updatedAt: Date

    /// Fixed, so two devices that set the same budget write the same document. Part of the stored
    /// data and of `firestore.rules`: never change it.
    public var id: ID { ID(rawValue: "\(categoryId.rawValue)_\(month.rawValue)") }

    public init(categoryId: Category.ID, month: MonthKey, limit: Money, isRemoved: Bool = false, updatedAt: Date = .now) {
        self.categoryId = categoryId
        self.month = month
        self.limit = limit
        self.isRemoved = isRemoved
        self.updatedAt = updatedAt
    }
}
