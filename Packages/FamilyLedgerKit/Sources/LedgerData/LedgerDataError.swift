/// Errors raised by the Firestore implementations.
public enum LedgerDataError: Error, Equatable, Sendable {
    /// The user document was missing from the cache and the server could not be reached.
    case unconfirmedHousehold
    /// A stored document is missing a required field or has the wrong type.
    case invalidDocument(path: String, field: String)
}
