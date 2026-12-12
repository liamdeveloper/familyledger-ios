/// Errors that repositories throw synchronously, before anything is written.
public enum LedgerError: Error, Equatable, Sendable {
    /// The document to update or delete, or the wallet a transaction refers to, does not exist.
    case notFound
    /// Transaction amounts must be greater than zero.
    case nonPositiveAmount
}
