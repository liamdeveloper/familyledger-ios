/// Signs the user in. Version 1 uses anonymous accounts; linking an email comes later.
public protocol AuthService: Sendable {
    /// The user restored from the device, if any. Available offline.
    var currentUserID: UserID? { get }

    /// Creates an anonymous account. Needs a network connection.
    func signInAnonymously() async throws -> UserID
}
