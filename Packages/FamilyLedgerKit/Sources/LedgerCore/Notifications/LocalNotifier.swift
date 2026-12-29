/// Shows notifications from this device, without a server. The app target passes in the system's
/// implementation; tests use `InMemoryLocalNotifier`.
public protocol LocalNotifier: Sendable {
    func permission() async -> NotificationPermission

    /// Asks the user. Returns when they have answered, or at once if they did before.
    func requestPermission() async

    /// Shows the notification now, also while the app is open.
    func send(_ notification: LocalNotification) async throws

    /// The IDs of the notifications the user tapped. One that started the app waits here until
    /// someone listens. For a single listener that never stops.
    var opened: AsyncStream<LocalNotification.ID> { get }
}

public enum NotificationPermission: Sendable {
    /// The user has not been asked.
    case notDetermined
    case denied
    case allowed
}

public struct LocalNotification: Identifiable, Equatable, Sendable {
    /// A new notification replaces the one with the same ID.
    public let id: String
    public let title: String
    public let body: String
    /// The system shows notifications of the same group together.
    public let group: String

    public init(id: String, title: String, body: String, group: String) {
        self.id = id
        self.title = title
        self.body = body
        self.group = group
    }
}
