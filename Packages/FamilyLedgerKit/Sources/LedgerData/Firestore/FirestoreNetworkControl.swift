@preconcurrency import FirebaseFirestore
import LedgerCore
import os

/// Switches Firestore's network access, for offline testing on a simulator.
/// While disabled, Firestore serves reads from its cache and queues writes, like a device
/// with no connection. Auth is not affected.
struct FirestoreNetworkControl: NetworkControl, @unchecked Sendable {
    // `Firestore` is thread-safe but not marked `Sendable` in the SDK.
    private let firestore: Firestore
    private let logger = Logger(subsystem: "FamilyLedger", category: "Network")

    init(firestore: Firestore) {
        self.firestore = firestore
    }

    func setNetworkEnabled(_ isEnabled: Bool) async {
        do {
            if isEnabled {
                try await firestore.enableNetwork()
            } else {
                try await firestore.disableNetwork()
            }
        } catch {
            logger.error("Switching network failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
