import LedgerCore
import Observation
import os

/// Drives the launch flow: sign in, find or create the household, then show the app.
@MainActor @Observable
public final class AppRootModel {
    public enum State: Equatable {
        case loading
        case ready(Session)
        /// Starting failed, usually because the first launch has no network. The user can retry.
        case failed
        /// No Firebase configuration was found (`GoogleService-Info.plist` is not committed).
        case notConfigured
    }

    public private(set) var state: State

    /// Set just before `state` becomes `.ready`.
    @ObservationIgnored public private(set) var repositories: LedgerRepositories?

    /// The notification the user tapped, until a screen has dealt with it. Kept here because a tap
    /// can start the app, long before there is a screen.
    var openedNotification: LocalNotification.ID?

    @ObservationIgnored private let dependencies: AppDependencies?
    @ObservationIgnored let notifier: (any LocalNotifier)?

    /// For the DEBUG-only offline switch in Settings.
    public var networkControl: (any NetworkControl)? { dependencies?.networkControl }
    @ObservationIgnored private var isStarting = false
    @ObservationIgnored private let logger = Logger(subsystem: "FamilyLedger", category: "Session")

    /// - Parameters:
    ///   - dependencies: `nil` when Firebase is not configured.
    ///   - notifier: `nil` in previews and when running tests: no notifications.
    public init(dependencies: AppDependencies?, notifier: (any LocalNotifier)? = nil) {
        self.dependencies = dependencies
        self.notifier = notifier
        self.state = dependencies == nil ? .notConfigured : .loading
    }

    /// Runs as long as the app.
    func followOpenedNotifications() async {
        guard let notifier else { return }
        for await id in notifier.opened { openedNotification = id }
    }

    /// Starts the session. Does nothing if it is already running or done.
    public func start() async {
        guard let dependencies, !isStarting else { return }
        if case .ready = state { return }

        isStarting = true
        defer { isStarting = false }
        state = .loading
        do {
            let session = try await dependencies.bootstrapper.start()
            repositories = dependencies.makeRepositories(session)
            state = .ready(session)
        } catch {
            logger.error("Starting session failed: \(error.localizedDescription, privacy: .public)")
            state = .failed
        }
    }
}
