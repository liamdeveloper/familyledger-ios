import Foundation
import LedgerCore
import os

/// Sends a notification when a budget of the current month reaches 80% or 100%.
///
/// It tells what is true now and was not told on this device before, not only what changed just now.
/// So it also tells about an expense from another device, and about a limit set below what is spent.
@MainActor
final class BudgetMonitor {
    /// The view calls `check()` when it changes.
    struct Trigger: Equatable {
        let month: MonthKey
        let budgets: MonthlyBudgets?
    }

    private static let group = "budget"

    private let currentBudgets: CurrentBudgetsModel
    private let household: Household.ID
    private let notifier: any LocalNotifier
    private let defaults: UserDefaults
    private let logger = Logger(subsystem: "FamilyLedger", category: "BudgetMonitor")

    init(
        currentBudgets: CurrentBudgetsModel, household: Household.ID, notifier: any LocalNotifier,
        defaults: UserDefaults = .standard
    ) {
        self.currentBudgets = currentBudgets
        self.household = household
        self.notifier = notifier
        self.defaults = defaults
    }

    var trigger: Trigger { Trigger(month: currentBudgets.month, budgets: currentBudgets.budgets) }

    /// Whether this is the ID of a notification about a budget.
    static func isAlert(_ id: LocalNotification.ID) -> Bool { id.hasPrefix(group + ".") }

    /// Call after a budget was saved, when its form is gone. iOS shows its question only once.
    func askForPermission() async {
        await notifier.requestPermission()
        await check()
    }

    /// Tells about the budgets that need it. Does nothing until the budgets of the month are known.
    ///
    /// Until the user has been asked, nothing counts as told: it is told if they allow it. After a
    /// refusal it does count, so allowing notifications later does not bring up old news.
    func check() async {
        guard currentBudgets.budgets != nil else { return }
        let permission = await notifier.permission()
        guard permission != .notDetermined else { return }

        // The budgets and even the month can be others by now. No `await` from here until the log is
        // stored: another check can run meanwhile and would tell the same.
        guard let budgets = currentBudgets.budgets else { return }
        let month = currentBudgets.month
        var log = storedLog
        let new = log.takeNew(from: budgets, in: month)
        guard !new.isEmpty else { return }
        storedLog = log
        guard permission == .allowed else { return }

        let notifications = (currentBudgets.categories ?? []).compactMap { category in
            new[category.id].map { progress in
                LocalNotification(
                    id: [Self.group, household.rawValue, category.id.rawValue, month.rawValue].joined(separator: "."),
                    title: progress.alertTitle(category: category.name), body: progress.alertBody, group: Self.group
                )
            }
        }
        for notification in notifications {
            do {
                try await notifier.send(notification)
            } catch {
                logger.error("Sending a notification failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// By household, so another one on the same phone starts with its own.
    private var storedLog: BudgetAlertLog {
        get {
            defaults.data(forKey: storageKey).flatMap { try? JSONDecoder().decode(BudgetAlertLog.self, from: $0) } ?? BudgetAlertLog()
        }
        set {
            defaults.set(try? JSONEncoder().encode(newValue), forKey: storageKey)
        }
    }

    private var storageKey: String { "budgetAlerts.\(household.rawValue)" }
}

private extension SpendingProgress {
    func alertTitle(category: String) -> String {
        if level == .warning {
            String(localized: "\(category): close to the limit", bundle: .module)
        } else if left == .zero {
            String(localized: "\(category): limit reached", bundle: .module)
        } else {
            String(localized: "\(category): over the limit", bundle: .module)
        }
    }

    var alertBody: String {
        String(localized: "\(spent.formatted()) of \(limit.formatted()) spent, \(leftText)", bundle: .module)
    }
}
