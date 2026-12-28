import LedgerCore
import Synchronization
import Testing
@testable import LedgerFeatures

@MainActor
struct AppRootModelTests {
    struct OfflineError: Error {}

    let auth = InMemoryAuthService(newUserID: UserID(rawValue: "new-user"))
    let households = InMemoryHouseholdRepository()

    private func makeModel() -> AppRootModel {
        makeModel(auth: auth)
    }

    private func makeModel(auth: any AuthService) -> AppRootModel {
        AppRootModel(dependencies: AppDependencies(
            bootstrapper: SessionBootstrapper(auth: auth, households: households),
            makeRepositories: { _ in .inMemory() }
        ))
    }

    @Test func startsLoadingThenBecomesReady() async throws {
        let model = makeModel()
        #expect(model.state == .loading)
        #expect(model.repositories == nil)

        await model.start()

        #expect(model.repositories != nil)
        let household = try #require(households.households.first)
        #expect(model.state == .ready(Session(userID: UserID(rawValue: "new-user"), householdID: household.id)))
    }

    @Test func failureCanBeRetried() async {
        let model = makeModel()
        auth.failSignIn(with: OfflineError())

        await model.start()
        #expect(model.state == .failed)

        auth.failSignIn(with: nil)
        await model.start()
        guard case .ready = model.state else {
            Issue.record("Expected ready, got \(model.state)")
            return
        }
    }

    @Test func startingAgainWhenReadyDoesNothing() async {
        let model = makeModel()
        await model.start()
        let readyState = model.state

        await model.start()

        #expect(model.state == readyState)
        #expect(auth.signInCount == 1)
        #expect(households.lookupCount == 1)
        #expect(households.households.count == 1)
    }

    @Test func overlappingStartsSignInAndCreateHouseholdOnce() async {
        let auth = HeldAuthService(newUserID: UserID(rawValue: "new-user"))
        let model = makeModel(auth: auth)
        var signInStarted = auth.signInStarted.makeAsyncIterator()

        let first = Task { await model.start() }
        await signInStarted.next()  // The first start is now suspended inside sign-in.

        await model.start()
        auth.releaseFirstSignIn()
        await first.value

        #expect(auth.signInCount == 1)
        #expect(households.households.count == 1)
        guard case .ready = model.state else {
            Issue.record("Expected ready, got \(model.state)")
            return
        }
    }

    /// A tap can start the app, long before the session is ready.
    @Test func keepsTheOpenedNotificationUntilItIsHandled() async {
        let notifier = InMemoryLocalNotifier()
        notifier.open("budget.1")
        let model = AppRootModel(dependencies: nil, notifier: notifier)
        await observing(model.followOpenedNotifications) {
            await waitUntil { model.openedNotification == "budget.1" }

            model.openedNotification = nil
            notifier.open("budget.1")
            await waitUntil { model.openedNotification == "budget.1" }
        }
    }

    @Test func withoutFirebaseItStaysNotConfigured() async {
        let model = AppRootModel(dependencies: nil)

        await model.start()

        #expect(model.state == .notConfigured)
    }
}

/// Auth fake whose first sign-in stays suspended until the test releases it,
/// so a second call can really run while the first one is in flight.
/// Later sign-ins return at once: a missing guard shows up as a failed expectation, not a hang.
private final class HeldAuthService: AuthService {
    private struct State {
        var currentUserID: UserID?
        var signInCount = 0
        var isReleased = false
        var heldSignIn: CheckedContinuation<Void, Never>?
    }

    private let state = Mutex(State())
    private let newUserID: UserID
    private let signInStartedContinuation: AsyncStream<Void>.Continuation

    /// Yields each time `signInAnonymously()` is entered.
    let signInStarted: AsyncStream<Void>

    init(newUserID: UserID) {
        self.newUserID = newUserID
        (signInStarted, signInStartedContinuation) = AsyncStream.makeStream()
    }

    var currentUserID: UserID? { state.withLock { $0.currentUserID } }
    var signInCount: Int { state.withLock { $0.signInCount } }

    func releaseFirstSignIn() {
        let held = state.withLock { state in
            state.isReleased = true
            defer { state.heldSignIn = nil }
            return state.heldSignIn
        }
        held?.resume()
    }

    func signInAnonymously() async throws -> UserID {
        let isFirst = state.withLock { state in
            state.signInCount += 1
            return state.signInCount == 1
        }
        signInStartedContinuation.yield()

        if isFirst {
            await withCheckedContinuation { continuation in
                let resumeNow = state.withLock { state in
                    if state.isReleased { return true }
                    state.heldSignIn = continuation
                    return false
                }
                if resumeNow { continuation.resume() }
            }
        }

        return state.withLock { state in
            state.currentUserID = newUserID
            return newUserID
        }
    }
}
