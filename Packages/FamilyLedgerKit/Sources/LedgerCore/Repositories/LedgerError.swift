/// Errors that repositories throw synchronously, before anything is written.
public enum LedgerError: Error, Equatable, Sendable {
    /// The document to update or delete, or the wallet a transaction refers to, does not exist.
    ///
    /// Only the in-memory fakes can throw this. Firestore finds out when the server rejects the
    /// write, after the call has returned, and then rolls the local change back.
    case notFound
    /// Transaction amounts, budget limits and the amounts of recurring rules must be greater than zero.
    case nonPositiveAmount
    /// The day of a recurring rule was recorded before, even if its transaction is deleted by now.
    /// Only thrown by the in-memory fakes, like `notFound`.
    case alreadyRecorded
}
