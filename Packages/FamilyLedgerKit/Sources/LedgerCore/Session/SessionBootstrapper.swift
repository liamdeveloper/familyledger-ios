import Foundation

/// Runs on every launch: signs in if needed and makes sure the user has a household.
///
/// First launch: sign in anonymously, then create a household with the default
/// wallet and categories.
/// Later launches: reuse the stored user and household, which works offline.
public struct SessionBootstrapper: Sendable {
    private let auth: any AuthService
    private let households: any HouseholdRepository
    private let householdName: @Sendable () -> String
    private let defaultWallets: @Sendable () -> [Wallet]
    private let defaultCategories: @Sendable () -> [Category]

    public init(
        auth: any AuthService,
        households: any HouseholdRepository,
        householdName: @escaping @Sendable () -> String = HouseholdDefaults.name,
        defaultWallets: @escaping @Sendable () -> [Wallet] = HouseholdDefaults.wallets,
        defaultCategories: @escaping @Sendable () -> [Category] = HouseholdDefaults.categories
    ) {
        self.auth = auth
        self.households = households
        self.householdName = householdName
        self.defaultWallets = defaultWallets
        self.defaultCategories = defaultCategories
    }

    public func start() async throws -> Session {
        let userID: UserID
        if let current = auth.currentUserID {
            userID = current
        } else {
            userID = try await auth.signInAnonymously()
        }

        if let existing = try await households.householdID(for: userID) {
            return Session(userID: userID, householdID: existing)
        }

        let household = Household(name: householdName(), ownerId: userID, memberIds: [userID])
        try households.create(household, wallets: defaultWallets(), categories: defaultCategories())
        return Session(userID: userID, householdID: household.id)
    }
}
