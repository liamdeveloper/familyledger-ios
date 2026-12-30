/// Recurring rules of one household. Writes follow the same offline rules as `WalletRepository`.
public protocol RecurringRuleRepository: Sendable {
    /// Emits all rules in any order, stopped ones included, then again after every change.
    func rules() -> AsyncThrowingStream<[RecurringRule], any Error>

    /// A new rule has recorded nothing yet, so `lastOccurrence` is never stored.
    func add(_ rule: RecurringRule) throws
}
