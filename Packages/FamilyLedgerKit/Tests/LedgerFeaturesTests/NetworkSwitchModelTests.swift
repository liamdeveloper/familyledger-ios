import LedgerCore
import Synchronization
import Testing
@testable import LedgerFeatures

/// Records the requested network states.
private final class NetworkControlSpy: NetworkControl {
    private let calls = Mutex<[Bool]>([])

    var requested: [Bool] { calls.withLock { $0 } }

    func setNetworkEnabled(_ isEnabled: Bool) async {
        calls.withLock { $0.append(isEnabled) }
    }
}

@MainActor
struct NetworkSwitchModelTests {
    @Test func startsOnline() {
        let model = NetworkSwitchModel(control: NetworkControlSpy())

        #expect(model.isNetworkEnabled)
        #expect(!model.isUpdating)
    }

    @Test func forwardsEachChange() async {
        let spy = NetworkControlSpy()
        let model = NetworkSwitchModel(control: spy)

        await model.setNetworkEnabled(false)
        #expect(!model.isNetworkEnabled)
        #expect(!model.isUpdating)

        await model.setNetworkEnabled(true)
        #expect(model.isNetworkEnabled)
        #expect(spy.requested == [false, true])
    }

    @Test func rootModelExposesTheNetworkControl() {
        let spy = NetworkControlSpy()
        let dependencies = AppDependencies(
            bootstrapper: SessionBootstrapper(auth: InMemoryAuthService(), households: InMemoryHouseholdRepository()),
            makeRepositories: { _ in .inMemory() },
            networkControl: spy
        )

        #expect(AppRootModel(dependencies: dependencies).networkControl != nil)
        #expect(AppRootModel(dependencies: nil).networkControl == nil)
    }
}
