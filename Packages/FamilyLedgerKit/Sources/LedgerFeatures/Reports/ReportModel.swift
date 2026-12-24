import Foundation
import LedgerCore
import Observation
import os

/// The totals of one month, over all wallets, hidden ones included.
@MainActor @Observable
final class ReportModel {
    private var monthSelection: MonthSelection
    private var transactions: [LedgerTransaction] = []
    /// The month `transactions` belong to; differs from `month` until the new month loads.
    private var loadedMonth: MonthKey?
    /// The transactions of `month` could not be loaded.
    private(set) var loadFailed = false

    @ObservationIgnored let calendar: Calendar
    @ObservationIgnored private let repository: any TransactionRepository
    @ObservationIgnored private let logger = Logger(subsystem: "FamilyLedger", category: "Report")

    init(repository: any TransactionRepository, calendar: Calendar = .ledger, now: Date = .now) {
        self.repository = repository
        self.calendar = calendar
        monthSelection = MonthSelection(now: now, calendar: calendar)
    }

    var month: MonthKey { monthSelection.month }

    var hasLoaded: Bool { loadedMonth == month }

    var isEmpty: Bool { transactions.isEmpty }

    var summary: MonthSummary { MonthSummary(transactions) }

    func showPreviousMonth() { monthSelection.showPrevious() }
    func showNextMonth() { monthSelection.showNext() }
    func followCurrentMonth(now: Date = .now) { monthSelection.followCurrent(now: now, calendar: calendar) }

    /// Follows the transactions of `month`. The view restarts it whenever `month` changes.
    func observeTransactions() async {
        let month = month
        loadFailed = false
        do {
            for try await transactions in repository.transactions(in: month) {
                // A late value from the previous month must not replace the new month's totals.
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
}
