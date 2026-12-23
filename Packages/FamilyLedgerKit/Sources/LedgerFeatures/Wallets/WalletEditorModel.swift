import Foundation
import LedgerCore
import Observation
import os

/// The form to create a wallet or edit one.
@MainActor @Observable
final class WalletEditorModel {
    enum Mode {
        case create
        case edit(Wallet)
    }

    /// Icons offered for wallets.
    static let icons: [IconCode] = [
        .wallet, .cash, .card, .bank, .coin,
        .chart, .bag, .cart, .house, .car, .gift, .people,
    ]

    var name: String
    /// The stored code. Kept as it is when this version does not know it.
    var icon: String
    /// The initial balance as typed. May be negative, e.g. for a credit card.
    var initialBalanceText: String

    @ObservationIgnored let mode: Mode
    /// A quick second tap on Save while the form closes must not add the wallet twice.
    @ObservationIgnored private var hasSaved = false
    @ObservationIgnored private let repository: any WalletRepository
    @ObservationIgnored private let logger = Logger(subsystem: "FamilyLedger", category: "WalletEditor")

    init(mode: Mode, repository: any WalletRepository) {
        self.mode = mode
        self.repository = repository
        switch mode {
        case .create:
            name = ""
            icon = Self.icons[0].rawValue
            initialBalanceText = ""
        case .edit(let wallet):
            name = wallet.name
            icon = wallet.icon
            initialBalanceText = MoneyInput.editingText(for: wallet.initialBalance)
        }
    }

    var isNew: Bool {
        if case .create = mode { true } else { false }
    }

    /// An empty field means zero, so a new wallet can be saved with just a name.
    var initialBalance: Money? {
        initialBalanceText.trimmingCharacters(in: .whitespaces).isEmpty
            ? .zero
            : MoneyInput.parse(initialBalanceText, allowsNegative: true)
    }

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var canSave: Bool { !trimmedName.isEmpty && initialBalance != nil }

    /// Saves to the local cache; it never waits for the server. Once saved, further calls do nothing.
    /// - Returns: `false` if the form is invalid or the repository rejected the write.
    func save() -> Bool {
        guard !hasSaved else { return true }
        guard canSave, let initialBalance else { return false }
        do {
            switch mode {
            case .create:
                try repository.add(Wallet(name: trimmedName, icon: icon, initialBalance: initialBalance))
            case .edit(let original):
                var wallet = original
                wallet.name = trimmedName
                wallet.icon = icon
                wallet.initialBalance = initialBalance
                try repository.update(wallet)
            }
            hasSaved = true
            return true
        } catch {
            logger.error("Saving wallet failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}
