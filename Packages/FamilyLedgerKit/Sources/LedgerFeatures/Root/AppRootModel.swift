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

    @ObservationIgnored private let dependencies: AppDependencies?

    /// For the DEBUG-only offline switch in Settings.
    public var networkControl: (any NetworkControl)? { dependencies?.networkControl }
    @ObservationIgnored private var isStarting = false
    @ObservationIgnored private let logger = Logger(subsystem: "FamilyLedger", category: "Session")

    /// - Parameter dependencies: `nil` when Firebase is not configured.
    public init(dependencies: AppDependencies?) {
        self.dependencies = dependencies
        self.state = dependencies == nil ? .notConfigured : .loading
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
