import Synchronization

/// Fake `AuthService` for tests and previews.
public final class InMemoryAuthService: AuthService {
    private struct State {
        var currentUserID: UserID?
        var signInError: (any Error & Sendable)?
        var signInCount = 0
    }

    private let state: Mutex<State>
    private let newUserID: UserID

    /// - Parameters:
    ///   - currentUserID: A user already restored from the device.
    ///   - newUserID: The ID that `signInAnonymously()` creates.
    public init(currentUserID: UserID? = nil, newUserID: UserID = UserID(rawValue: "anonymous-user")) {
        self.state = Mutex(State(currentUserID: currentUserID))
        self.newUserID = newUserID
    }

    public var currentUserID: UserID? { state.withLock { $0.currentUserID } }

    /// How many times `signInAnonymously()` was called.
    public var signInCount: Int { state.withLock { $0.signInCount } }

    /// Makes later sign-ins throw `error`, or succeed again when `nil`.
    public func failSignIn(with error: (any Error & Sendable)?) {
        state.withLock { $0.signInError = error }
    }

    public func signInAnonymously() async throws -> UserID {
        try state.withLock { state in
            state.signInCount += 1
            if let error = state.signInError { throw error }
            state.currentUserID = newUserID
            return newUserID
        }
    }
}

/// Fake `HouseholdRepository` for tests and previews.
public final class InMemoryHouseholdRepository: HouseholdRepository {
    private struct State {
        var households: [Household.ID: Household] = [:]
        var householdByUser: [UserID: Household.ID] = [:]
        var wallets: [Household.ID: [Wallet]] = [:]
        var categories: [Household.ID: [Category]] = [:]
        var lookupError: (any Error & Sendable)?
        var lookupCount = 0
    }

    private let state: Mutex<State>

    /// - Parameter households: Existing households; each owner is linked to theirs.
    public init(households: [Household] = []) {
        var initial = State()
        for household in households {
            initial.households[household.id] = household
            initial.householdByUser[household.ownerId] = household.id
        }
        self.state = Mutex(initial)
    }

    public var households: [Household] { state.withLock { Array($0.households.values) } }

    public func wallets(in household: Household.ID) -> [Wallet] {
        state.withLock { $0.wallets[household] ?? [] }
    }

    public func categories(in household: Household.ID) -> [Category] {
        state.withLock { $0.categories[household] ?? [] }
    }

    /// How many times `householdID(for:)` was called.
    public var lookupCount: Int { state.withLock { $0.lookupCount } }

    /// Makes later lookups throw `error`, or succeed again when `nil`.
    public func failLookups(with error: (any Error & Sendable)?) {
        state.withLock { $0.lookupError = error }
    }

    public func householdID(for user: UserID) async throws -> Household.ID? {
        try state.withLock { state in
            state.lookupCount += 1
            if let error = state.lookupError { throw error }
            return state.householdByUser[user]
        }
    }

    public func create(_ household: Household, wallets: [Wallet], categories: [Category]) throws {
        state.withLock { state in
            state.households[household.id] = household
            state.householdByUser[household.ownerId] = household.id
            state.wallets[household.id] = wallets
            state.categories[household.id] = categories
        }
    }
}
