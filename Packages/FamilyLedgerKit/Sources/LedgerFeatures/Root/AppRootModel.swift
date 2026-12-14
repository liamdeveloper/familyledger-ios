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

    @ObservationIgnored private let bootstrapper: SessionBootstrapper?
    @ObservationIgnored private var isStarting = false
    @ObservationIgnored private let logger = Logger(subsystem: "FamilyLedger", category: "Session")

    /// - Parameter bootstrapper: `nil` when Firebase is not configured.
    public init(bootstrapper: SessionBootstrapper?) {
        self.bootstrapper = bootstrapper
        self.state = bootstrapper == nil ? .notConfigured : .loading
    }

    /// Starts the session. Does nothing if it is already running or done.
    public func start() async {
        guard let bootstrapper, !isStarting else { return }
        if case .ready = state { return }

        isStarting = true
        defer { isStarting = false }
        state = .loading
        do {
            state = .ready(try await bootstrapper.start())
        } catch {
            logger.error("Starting session failed: \(error.localizedDescription, privacy: .public)")
            state = .failed
        }
    }
}
