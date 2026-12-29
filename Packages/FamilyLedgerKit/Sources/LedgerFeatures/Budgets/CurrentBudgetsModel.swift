import Foundation
import LedgerCore
import Observation
import os

/// The budgets of the current month, for the badge on the Budgets tab. It belongs to the tab view,
/// so it is up to date on every tab, whatever month the tabs show.
///
/// It costs no extra reads while a tab shows the same month: Firestore serves equal queries from
/// one connection.
@MainActor @Observable
final class CurrentBudgetsModel {
    /// The view restarts `observe()` when it changes.
    private(set) var load: MonthLoad
    /// `nil` until the transactions, budgets and categories of `month` are all here, and after a
    /// failure: a number from only some of them would be wrong.
    private(set) var budgets: MonthlyBudgets?

    @ObservationIgnored private var transactions: [LedgerTransaction]?
    @ObservationIgnored private var resolver: BudgetResolver?
    /// All of them, sorted by name. Never `nil` when `budgets` is not.
    @ObservationIgnored private(set) var categories: [LedgerCore.Category]?
    @ObservationIgnored private var hasFailed = false
    @ObservationIgnored private let repositories: LedgerRepositories
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let logger = Logger(subsystem: "FamilyLedger", category: "CurrentBudgets")

    init(repositories: LedgerRepositories, calendar: Calendar = .ledger, now: Date = .now) {
        self.repositories = repositories
        self.calendar = calendar
        load = MonthLoad(month: MonthKey(date: now, calendar: calendar))
    }

    var month: MonthKey { load.month }

    /// 0 while the budgets are not known.
    var exceededCount: Int { budgets?.exceededCount ?? 0 }

    /// Moves on when a new month has begun, and tries again after a failure. Otherwise does nothing.
    func followCurrentMonth(now: Date = .now) {
        let month = MonthKey(date: now, calendar: calendar)
        guard month != self.month || hasFailed else { return }
        load = MonthLoad(month: month, attempt: load.attempt + 1)
        hasFailed = false
        transactions = nil
        resolver = nil
        categories = nil
        update()
    }

    /// Follows everything the budgets of `month` depend on.
    func observe() async {
        // Read once: a new month can begin while the streams open, and must not get this one's values.
        let load = load
        async let transactions: Void = follow(repositories.transactions.transactions(in: load.month), for: load) { $0.transactions = $1 }
        async let budgets: Void = follow(repositories.budgets.budgets(), for: load) { $0.resolver = BudgetResolver($1) }
        async let categories: Void = follow(repositories.categories.categories(), for: load) { $0.categories = $1 }
        _ = await (transactions, budgets, categories)
    }

    private func follow<Element: Sendable>(
        _ stream: AsyncThrowingStream<Element, any Error>,
        for load: MonthLoad,
        receive: @MainActor (CurrentBudgetsModel, Element) -> Void
    ) async {
        do {
            for try await element in stream {
                // A late value of the month before must not count for the new one.
                guard load == self.load else { return }
                receive(self, element)
                update()
            }
        } catch is CancellationError {
            // The month changed or the view went away.
        } catch {
            logger.error("Stream failed: \(error.localizedDescription, privacy: .public)")
            guard load == self.load else { return }
            hasFailed = true
            update()
        }
    }

    private func update() {
        var new: MonthlyBudgets?
        if !hasFailed, let transactions, let resolver, let categories {
            new = MonthlyBudgets(limits: resolver.limits(in: month), transactions: transactions, categories: categories)
        }
        // Most changes do not touch a budget; the tab bar need not be drawn again for them.
        if new != budgets { budgets = new }
    }
}
