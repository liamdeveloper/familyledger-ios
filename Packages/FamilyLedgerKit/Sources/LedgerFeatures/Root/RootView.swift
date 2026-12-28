import LedgerCore
import SwiftUI

/// Shows the launch state, then the main tabs once a session is ready.
public struct RootView: View {
    @Bindable private var model: AppRootModel

    public init(model: AppRootModel) {
        self.model = model
    }

    public var body: some View {
        content
            .tint(Theme.tint)
            .task { await model.start() }
            .task { await model.followOpenedNotifications() }
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .loading:
            ProgressView {
                Text("Setting up…", bundle: .module)
            }
        case .ready(let session):
            if let repositories = model.repositories {
                MainTabView(
                    repositories: repositories, session: session, networkControl: model.networkControl,
                    notifier: model.notifier, openedNotification: $model.openedNotification
                )
            }
        case .failed:
            ContentUnavailableView {
                Label {
                    Text("Couldn't Connect", bundle: .module)
                } icon: {
                    Image(systemName: "wifi.exclamationmark")
                }
            } description: {
                Text("The first launch needs an internet connection. Check your connection and try again.", bundle: .module)
            } actions: {
                Button {
                    Task { await model.start() }
                } label: {
                    Text("Try Again", bundle: .module)
                }
                .buttonStyle(AccentButtonStyle())
            }
        case .notConfigured:
            ContentUnavailableView {
                Label {
                    Text("Firebase Not Configured", bundle: .module)
                } icon: {
                    Image(systemName: "gearshape.2")
                }
            } description: {
                Text("Add GoogleService-Info.plist to App/Resources, then build again.", bundle: .module)
            }
        }
    }
}

#Preview("Ready") {
    RootView(model: AppRootModel(dependencies: AppDependencies(
        bootstrapper: SessionBootstrapper(
            auth: InMemoryAuthService(),
            households: InMemoryHouseholdRepository()
        ),
        makeRepositories: { _ in .inMemory() }
    )))
}

#Preview("Not configured") {
    RootView(model: AppRootModel(dependencies: nil))
}
