import LedgerCore
import Observation
import os

/// The wallet list: active and archived wallets and the total balance.
@MainActor @Observable
final class WalletListModel {
    private(set) var wallets: [Wallet] = []
    /// `false` until the first value arrives, so the view can tell "loading" from "no wallets".
    private(set) var hasLoaded = false
    /// The live stream ended with an error; the list stops updating.
    private(set) var loadFailed = false
    /// A write was rejected before reaching the database. Cleared by the view after showing it.
    var writeFailed = false

    @ObservationIgnored private let repository: any WalletRepository
    @ObservationIgnored private let logger = Logger(subsystem: "FamilyLedger", category: "WalletList")

    init(repository: any WalletRepository) {
        self.repository = repository
    }

    var activeWallets: [Wallet] { wallets.filter { !$0.isArchived } }
    var archivedWallets: [Wallet] { wallets.filter(\.isArchived) }

    /// The sum of active wallets. Archived wallets are kept for history but not counted.
    var totalBalance: Money { activeWallets.reduce(.zero) { $0 + $1.balance } }

    /// Follows the repository until the calling task is cancelled.
    func observe() async {
        loadFailed = false
        do {
            for try await wallets in repository.wallets() {
                self.wallets = wallets
                hasLoaded = true
            }
        } catch {
            logger.error("Wallet stream failed: \(error.localizedDescription, privacy: .public)")
            loadFailed = true
        }
    }

    /// Archiving hides the wallet from pickers and the total; it never deletes data.
    func setArchived(_ isArchived: Bool, for wallet: Wallet) {
        var updated = wallet
        updated.isArchived = isArchived
        do {
            try repository.update(updated)
        } catch {
            logger.error("Archiving wallet failed: \(error.localizedDescription, privacy: .public)")
            writeFailed = true
        }
    }
}
