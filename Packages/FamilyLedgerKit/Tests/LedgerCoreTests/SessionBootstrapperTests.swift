import Testing
@testable import LedgerCore

struct SessionBootstrapperTests {
    struct OfflineError: Error {}

    let newUser = UserID(rawValue: "new-user")
    let auth: InMemoryAuthService
    let households = InMemoryHouseholdRepository()

    init() {
        auth = InMemoryAuthService(newUserID: newUser)
    }

    private func bootstrapper(auth: InMemoryAuthService, households: InMemoryHouseholdRepository) -> SessionBootstrapper {
        SessionBootstrapper(auth: auth, households: households, householdName: { "Home" })
    }

    @Test func firstLaunchSignsInAndCreatesHouseholdWithDefaults() async throws {
        let session = try await bootstrapper(auth: auth, households: households).start()

        #expect(auth.signInCount == 1)
        #expect(session.userID == newUser)
        let household = try #require(households.households.first)
        #expect(households.households.count == 1)
        #expect(household.id == session.householdID)
        #expect(household.name == "Home")
        #expect(household.ownerId == newUser)
        #expect(household.memberIds == [newUser])
        #expect(households.categories(in: household.id).count == HouseholdDefaults.categories().count)
        let wallet = try #require(households.wallets(in: household.id).first)
        #expect(households.wallets(in: household.id).count == 1)
        #expect(wallet.name == "Cash")
        #expect(wallet.balance == .zero)
        #expect(!wallet.isArchived)
    }

    @Test func laterLaunchReusesUserAndHousehold() async throws {
        let existing = Household(name: "Home", ownerId: Fixtures.user, memberIds: [Fixtures.user])
        let auth = InMemoryAuthService(currentUserID: Fixtures.user)
        let households = InMemoryHouseholdRepository(households: [existing])

        let session = try await bootstrapper(auth: auth, households: households).start()

        #expect(session == Session(userID: Fixtures.user, householdID: existing.id))
        #expect(auth.signInCount == 0)
        #expect(households.households.count == 1)
    }

    @Test func restoredUserWithoutHouseholdGetsOne() async throws {
        let auth = InMemoryAuthService(currentUserID: Fixtures.user)

        let session = try await bootstrapper(auth: auth, households: households).start()

        #expect(auth.signInCount == 0)
        #expect(session.userID == Fixtures.user)
        #expect(households.households.map(\.id) == [session.householdID])
    }

    @Test func signInFailureCreatesNothing() async {
        auth.failSignIn(with: OfflineError())

        await #expect(throws: OfflineError.self) {
            try await bootstrapper(auth: auth, households: households).start()
        }
        #expect(households.households.isEmpty)
    }

    @Test func unconfirmedLookupNeverCreatesASecondHousehold() async {
        let auth = InMemoryAuthService(currentUserID: Fixtures.user)
        households.failLookups(with: OfflineError())

        await #expect(throws: OfflineError.self) {
            try await bootstrapper(auth: auth, households: households).start()
        }
        #expect(households.households.isEmpty)
    }
}

struct HouseholdDefaultsTests {
    @Test func defaultCategoriesCoverBothKindsWithUniqueIDs() {
        let categories = HouseholdDefaults.categories()

        #expect(Set(categories.map(\.id)).count == categories.count)
        #expect(Set(categories.map(\.kind)) == [.income, .expense])
        #expect(categories.allSatisfy { $0.isDefault && !$0.isArchived })
        #expect(categories.allSatisfy { !$0.name.isEmpty && !$0.icon.isEmpty })
        #expect(categories.allSatisfy { $0.colorHex.wholeMatch(of: /#[0-9A-F]{6}/) != nil })
    }

    @Test func defaultChildrenAreGroupedUnderVisibleParents() {
        let groups = CategoryTree(HouseholdDefaults.categories()).visibleGroups(of: .expense)
        let children = Dictionary(uniqueKeysWithValues: groups.map { ($0.category.name, $0.children.map(\.name)) })

        #expect(children["Bills & Utilities"] == ["Rent", "Electricity", "Water", "Phone", "Internet", "Other Bills"])
        #expect(children["Shopping"] == ["Personal Items", "Household Items", "Beauty"])
        #expect(children["Food & Drink"] == [])
        #expect(children["Housing"] == nil)
        #expect(groups.count == 8)
    }

    @Test func eachCallCreatesNewIDs() {
        let first = Set(HouseholdDefaults.categories().map(\.id))
        let second = Set(HouseholdDefaults.categories().map(\.id))
        #expect(first.isDisjoint(with: second))
    }

    @Test func householdNameIsNotEmpty() {
        #expect(!HouseholdDefaults.name().isEmpty)
    }
}
