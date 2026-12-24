import Foundation
import LedgerCore
import Observation
import os

/// The totals of one month, overall and by category, over all wallets, hidden ones included.
@MainActor @Observable
final class ReportModel {
    private var monthSelection: MonthSelection
    /// The kind whose categories are shown.
    var kind: TransactionKind = .expense
    private(set) var report = MonthlyReport(transactions: [], categories: [])
    private var transactions: [LedgerTransaction] = [] { didSet { updateReport() } }
    private var categories: [LedgerCore.Category] = [] { didSet { updateReport() } }
    /// The month `transactions` belong to; differs from `month` until the new month loads.
    private var loadedMonth: MonthKey?
    /// The transactions of `month` could not be loaded.
    private(set) var loadFailed = false
    /// Until then `report` has the right totals, but `entries` does not know any category.
    private(set) var hasLoadedCategories = false
    private(set) var categoriesFailed = false

    @ObservationIgnored let calendar: Calendar
    @ObservationIgnored private let repositories: LedgerRepositories
    @ObservationIgnored private let logger = Logger(subsystem: "FamilyLedger", category: "Report")

    init(repositories: LedgerRepositories, calendar: Calendar = .ledger, now: Date = .now) {
        self.repositories = repositories
        self.calendar = calendar
        monthSelection = MonthSelection(now: now, calendar: calendar)
    }

    var month: MonthKey { monthSelection.month }

    var hasLoaded: Bool { loadedMonth == month }

    var isEmpty: Bool { transactions.isEmpty }

    var summary: MonthSummary { report.summary }

    var entries: [MonthlyReport.Entry] { report.entries(of: kind) }

    func showPreviousMonth() { monthSelection.showPrevious() }
    func showNextMonth() { monthSelection.showNext() }
    func followCurrentMonth(now: Date = .now) { monthSelection.followCurrent(now: now, calendar: calendar) }

    /// Follows the transactions of `month`. The view restarts it whenever `month` changes.
    func observeTransactions() async {
        let month = month
        loadFailed = false
        do {
            for try await transactions in repositories.transactions.transactions(in: month) {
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

    /// The view restarts it with every month, so changing the month tries again after a failure.
    func observeCategories() async {
        categoriesFailed = false
        do {
            for try await categories in repositories.categories.categories() {
                self.categories = categories
                hasLoadedCategories = true
            }
        } catch is CancellationError {
            // The month changed or the view went away.
        } catch {
            logger.error("Category stream failed: \(error.localizedDescription, privacy: .public)")
            categoriesFailed = true
        }
    }

    private func updateReport() {
        report = MonthlyReport(transactions: transactions, categories: categories)
    }
}
