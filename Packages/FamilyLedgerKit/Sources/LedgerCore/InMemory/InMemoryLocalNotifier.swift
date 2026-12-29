import Synchronization

/// Fake `LocalNotifier` for tests.
public final class InMemoryLocalNotifier: LocalNotifier {
    private struct State {
        var permission: NotificationPermission
        var requestCount = 0
        var sent: [LocalNotification] = []
        var isHoldingPermission = false
        var held: [CheckedContinuation<Void, Never>] = []
    }

    private let state: Mutex<State>
    private let answer: NotificationPermission
    private let openedContinuation: AsyncStream<LocalNotification.ID>.Continuation
    public let opened: AsyncStream<LocalNotification.ID>

    /// - Parameter answer: What the user chooses when asked.
    public init(permission: NotificationPermission = .allowed, answer: NotificationPermission = .allowed) {
        state = Mutex(State(permission: permission))
        self.answer = answer
        (opened, openedContinuation) = AsyncStream.makeStream()
    }

    public var sent: [LocalNotification] { state.withLock { $0.sent } }
    public var requestCount: Int { state.withLock { $0.requestCount } }
    /// How many calls of `permission()` wait for `releasePermission()`.
    public var heldCount: Int { state.withLock { $0.held.count } }

    /// The user taps a notification.
    public func open(_ id: LocalNotification.ID) { openedContinuation.yield(id) }

    /// Makes later calls of `permission()` wait, so that a test can overlap them.
    public func holdPermission() { state.withLock { $0.isHoldingPermission = true } }

    public func releasePermission() {
        let held = state.withLock { state in
            state.isHoldingPermission = false
            defer { state.held = [] }
            return state.held
        }
        held.forEach { $0.resume() }
    }

    public func permission() async -> NotificationPermission {
        await withCheckedContinuation { continuation in
            let isHeld = state.withLock { state in
                if state.isHoldingPermission { state.held.append(continuation) }
                return state.isHoldingPermission
            }
            if !isHeld { continuation.resume() }
        }
        return state.withLock { $0.permission }
    }

    public func requestPermission() async {
        state.withLock { state in
            state.requestCount += 1
            if state.permission == .notDetermined { state.permission = answer }
        }
    }

    public func send(_ notification: LocalNotification) async throws {
        state.withLock { $0.sent.append(notification) }
    }
}
