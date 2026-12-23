/// Wallets of one household.
///
/// Writes are synchronous on purpose: they update the local cache immediately and never
/// wait for the server, so they work offline. They only throw for local validation errors.
public protocol WalletRepository: Sendable {
    /// Emits the current wallets, including archived ones, sorted by `createdAt`,
    /// then again after every change.
    func wallets() -> AsyncThrowingStream<[Wallet], any Error>

    /// A new wallet has no transactions, so `transactionsTotal` is always stored as zero.
    func add(_ wallet: Wallet) throws

    /// Saves name, icon, initial balance and archive state. Never writes `transactionsTotal`,
    /// which only changes through transaction writes.
    func update(_ wallet: Wallet) throws
}
