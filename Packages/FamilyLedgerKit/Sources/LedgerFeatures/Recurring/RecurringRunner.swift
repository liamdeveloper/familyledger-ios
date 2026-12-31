import Foundation
import LedgerCore
import Observation
import os

/// Records the recurring transactions that are due, also those of days when the app was closed.
///
/// It belongs to the tab view, so it works on every tab.
@MainActor @Observable
final class RecurringRunner {
    /// The view restarts `observe()` when it changes.
    private(set) var attempt = 0

    @ObservationIgnored private var rules: [RecurringRule] = []
    /// The newest day recorded here, by rule. The rules can still be an older version that arrives
    /// late. And when the server rejects a day, its rule goes back to the old version: without this
    /// the day would be recorded and rejected again and again. The next launch tries it once more.
    @ObservationIgnored private var recorded: [RecurringRule.ID: DayKey] = [:]
    @ObservationIgnored private var hasFailed = false
    @ObservationIgnored private let repository: any RecurringRuleRepository
    @ObservationIgnored private let userID: UserID
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let logger = Logger(subsystem: "FamilyLedger", category: "RecurringRunner")

    init(repository: any RecurringRuleRepository, userID: UserID, calendar: Calendar = .ledger, now: @escaping () -> Date = { .now }) {
        self.repository = repository
        self.userID = userID
        self.calendar = calendar
        self.now = now
    }

    /// Records what is due whenever the rules arrive or change.
    func observe() async {
        do {
            for try await rules in repository.rules() {
                self.rules = rules
                run()
            }
        } catch is CancellationError {
            // The view went away.
        } catch {
            logger.error("Rule stream failed: \(error.localizedDescription, privacy: .public)")
            hasFailed = true
        }
    }

    /// Call when the app comes back or a new day begins. Also reads the rules again after a failure.
    func resume() {
        if hasFailed {
            hasFailed = false
            attempt += 1
        }
        run()
    }

    /// Records every day that is due, oldest first. Without an `await`, so two calls cannot overlap.
    func run() {
        let now = now()
        let today = DayKey(date: now, calendar: calendar)
        for rule in rules {
            for day in rule.dueOccurrences(until: today, recorded: recorded[rule.id]) {
                do {
                    try repository.record(day, of: rule, createdBy: userID, at: now)
                    recorded[rule.id] = day
                } catch {
                    logger.error("Recording \(day, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
                    // A later day would move `lastOccurrence` past this one.
                    break
                }
            }
        }
    }
}
