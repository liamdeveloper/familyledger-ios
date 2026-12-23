import Foundation
import LedgerCore
import Observation
import os

/// The transactions of one month, grouped by day, plus the wallets and categories needed to
/// show and edit them.
@MainActor @Observable
final class TransactionListModel {
    private var monthSelection: MonthSelection
    private(set) var transactions: [LedgerTransaction] = []
    /// The month `transactions` belong to; differs from `month` until the new month loads.
    private(set) var loadedMonth: MonthKey?
    private(set) var wallets: [Wallet] = []
    private(set) var categories: [LedgerCore.Category] = []
    private var hasLoadedWallets = false
    private var hasLoadedCategories = false
    /// The transactions of `month` could not be loaded.
    private(set) var loadFailed = false
    private(set) var walletsFailed = false
    private(set) var categoriesFailed = false
    /// Changes to make the view load the wallets and categories again.
    private(set) var editorDataAttempt = 0
    var writeFailed = false

    @ObservationIgnored let repositories: LedgerRepositories
    @ObservationIgnored let userID: UserID
    @ObservationIgnored let calendar: Calendar
    @ObservationIgnored private let logger = Logger(subsystem: "FamilyLedger", category: "TransactionList")

    init(repositories: LedgerRepositories, userID: UserID, calendar: Calendar = .ledger, now: Date = .now) {
        self.repositories = repositories
        self.userID = userID
        self.calendar = calendar
        monthSelection = MonthSelection(now: now, calendar: calendar)
    }

    var month: MonthKey { monthSelection.month }

    var hasLoaded: Bool { loadedMonth == month }

    /// The form copies the wallets and categories when it opens, so it must not open before
    /// both have arrived: it would stay empty.
    var canOpenEditor: Bool { hasLoadedWallets && hasLoadedCategories }

    /// The form cannot open until the wallets or categories are loaded again.
    var editorDataFailed: Bool { !canOpenEditor && (walletsFailed || categoriesFailed) }

    var dayGroups: [TransactionDayGroup] { TransactionDayGroup.groups(transactions, calendar: calendar) }

    var summary: MonthSummary { MonthSummary(transactions) }

    var hasActiveWallet: Bool { wallets.contains { !$0.isArchived } }

    func wallet(id: Wallet.ID) -> Wallet? { wallets.first { $0.id == id } }

    func category(id: LedgerCore.Category.ID) -> LedgerCore.Category? { categories.first { $0.id == id } }

    /// The current stored version of a transaction, or `nil` once it is deleted. Edits and
    /// deletes compute the balance change from this, never from a copy taken earlier.
    func latestVersion(of id: LedgerTransaction.ID) -> LedgerTransaction? {
        transactions.first { $0.id == id }
    }

    func showPreviousMonth() { monthSelection.showPrevious() }
    func showNextMonth() { monthSelection.showNext() }
    func followCurrentMonth(now: Date = .now) { monthSelection.followCurrent(now: now, calendar: calendar) }

    /// Shows the month of a transaction that was just added or moved to another date, so it does
    /// not seem to be lost. Any other edit stays in the month on screen.
    func showMonth(of transaction: LedgerTransaction, replacing old: LedgerTransaction?) {
        guard transaction.date != old?.date else { return }
        monthSelection.show(MonthKey(date: transaction.date, calendar: calendar))
    }

    func reloadEditorData() { editorDataAttempt += 1 }

    // MARK: Streams

    /// Follows the transactions of `month`. The view restarts it whenever `month` changes.
    func observeTransactions() async {
        let month = month
        loadFailed = false
        do {
            for try await transactions in repositories.transactions.transactions(in: month) {
                // A late value from the previous month must not replace the new month's list.
                guard month == self.month else { break }
                self.transactions = transactions
                loadedMonth = month
            }
        } catch is CancellationError {
            // The month changed or the view went away.
        } catch {
            logger.error("Transaction stream failed: \(error.localizedDescription, privacy: .public)")
            // A late failure of the previous month says nothing about the new one.
            if month == self.month { loadFailed = true }
        }
    }

    func observeWallets() async {
        walletsFailed = false
        do {
            for try await wallets in repositories.wallets.wallets() {
                self.wallets = wallets
                hasLoadedWallets = true
            }
        } catch {
            logger.error("Wallet stream failed: \(error.localizedDescription, privacy: .public)")
            walletsFailed = true
        }
    }

    func observeCategories() async {
        categoriesFailed = false
        do {
            for try await categories in repositories.categories.categories() {
                self.categories = categories
                hasLoadedCategories = true
            }
        } catch {
            logger.error("Category stream failed: \(error.localizedDescription, privacy: .public)")
            categoriesFailed = true
        }
    }

    // MARK: Writes

    /// Deletes the stored version of `transaction`. Does nothing if it is already gone, so a
    /// second swipe or tap cannot subtract its amount from the wallet twice.
    func delete(_ transaction: LedgerTransaction) {
        guard let latest = latestVersion(of: transaction.id) else { return }
        let previous = transactions
        // Remove it now rather than waiting for the stream, so a repeated delete finds nothing.
        transactions.removeAll { $0.id == latest.id }
        do {
            try repositories.transactions.delete(latest)
        } catch {
            logger.error("Deleting transaction failed: \(error.localizedDescription, privacy: .public)")
            transactions = previous
            writeFailed = true
        }
    }
}
