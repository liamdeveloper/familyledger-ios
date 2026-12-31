import Foundation

/// Recurring rules of one household. Writes follow the same offline rules as `WalletRepository`.
public protocol RecurringRuleRepository: Sendable {
    /// Emits all rules in any order, stopped ones included, then again after every change.
    func rules() -> AsyncThrowingStream<[RecurringRule], any Error>

    /// A new rule has recorded nothing yet, so `lastOccurrence` is never stored.
    func add(_ rule: RecurringRule) throws

    /// Writes only what differs from `old`, so an edit made offline does not undo another device's.
    /// The kind and the category are written together, because a category belongs to one kind.
    /// Never writes `lastOccurrence`, `isArchived` or who created it and when.
    /// - Parameter old: The stored version of the same rule.
    func update(_ rule: RecurringRule, replacing old: RecurringRule) throws

    /// Stops a rule for good.
    func stop(_ id: RecurringRule.ID, at date: Date) throws

    /// Records one of the `dueOccurrences` of `rule`: the transaction, the balance of its wallet and
    /// the rule's `lastOccurrence`, all or nothing. Record the days of a rule in order.
    /// - Parameter date: When it is recorded; the transaction is dated noon of `day`.
    func record(_ day: DayKey, of rule: RecurringRule, createdBy user: UserID, at date: Date) throws
}
