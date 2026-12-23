/// Finds and creates the household a user belongs to.
public protocol HouseholdRepository: Sendable {
    /// The household linked to `user`.
    ///
    /// Returns `nil` only when it is confirmed that the user has no household yet.
    /// Throws when that cannot be confirmed (for example offline with nothing cached),
    /// so callers never create a second household by mistake.
    func householdID(for user: UserID) async throws -> Household.ID?

    /// Creates `household`, links its owner to it and adds `wallets` and `categories`, in one
    /// atomic write.
    /// Like other writes, it updates the local cache immediately and never waits for the server.
    func create(_ household: Household, wallets: [Wallet], categories: [Category]) throws
}
