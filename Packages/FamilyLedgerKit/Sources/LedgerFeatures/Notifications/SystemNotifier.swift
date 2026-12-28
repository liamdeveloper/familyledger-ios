import LedgerCore
import UserNotifications

/// `LocalNotifier` backed by iOS. The only place that uses `UserNotifications`.
///
/// Create it in the `init` of the app, never in tests or previews: iOS reports a tap that starts the
/// app only to a delegate that is there before launching has finished.
public final class SystemNotifier: NSObject, LocalNotifier {
    public let opened: AsyncStream<LocalNotification.ID>
    private let openedContinuation: AsyncStream<LocalNotification.ID>.Continuation

    /// The system does not keep its delegate alive, so the app has to keep this object.
    public override init() {
        (opened, openedContinuation) = AsyncStream.makeStream()
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    public func permission() async -> NotificationPermission {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: .notDetermined
        case .denied: .denied
        default: .allowed
        }
    }

    public func requestPermission() async {
        // Fails only when notifications are not possible at all; `permission()` then says so.
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    public func send(_ notification: LocalNotification) async throws {
        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.body = notification.body
        content.threadIdentifier = notification.group
        content.sound = .default
        try await UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: notification.id, content: content, trigger: nil)
        )
    }
}

/// Uses the completion handlers, not the `async` versions: those can call the handler off the main
/// thread, which UIKit does not expect after a tap.
extension SystemNotifier: UNUserNotificationCenterDelegate {
    /// Without this iOS shows nothing while the app is open.
    public func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        openedContinuation.yield(response.notification.request.identifier)
        completionHandler()
    }
}
