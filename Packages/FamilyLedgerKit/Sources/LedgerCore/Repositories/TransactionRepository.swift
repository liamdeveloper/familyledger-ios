/// Transactions of one household. Each write also increments the affected wallets'
/// `transactionsTotal` by `BalanceDelta.changes(from:to:)`, atomically and offline-safe.
public protocol TransactionRepository: Sendable {
    /// Emits the transactions dated in `month`, newest first, then again after every change.
    func transactions(in month: MonthKey) -> AsyncThrowingStream<[LedgerTransaction], any Error>

    func add(_ transaction: LedgerTransaction) throws

    /// - Parameter old: The stored version of the same transaction, used to compute the
    ///   balance change without reading from the server.
    func update(_ transaction: LedgerTransaction, replacing old: LedgerTransaction) throws

    func delete(_ transaction: LedgerTransaction) throws
}
