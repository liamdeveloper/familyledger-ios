import LedgerCore
import Observation

/// State of the DEBUG-only offline switch in Settings.
@MainActor @Observable
final class NetworkSwitchModel {
    /// What the switch shows. Changes at once; the database follows shortly after.
    private(set) var isNetworkEnabled = true
    /// The last requested change has not finished yet.
    private(set) var isUpdating = false

    @ObservationIgnored private let control: any NetworkControl
    @ObservationIgnored private var latestRequest = 0

    init(control: any NetworkControl) {
        self.control = control
    }

    func setNetworkEnabled(_ isEnabled: Bool) async {
        isNetworkEnabled = isEnabled
        latestRequest += 1
        let request = latestRequest
        isUpdating = true
        await control.setNetworkEnabled(isEnabled)
        // A newer toggle may have started while this one was suspended; it owns `isUpdating`.
        if request == latestRequest { isUpdating = false }
    }
}
