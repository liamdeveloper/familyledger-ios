import Foundation
import LedgerCore
import Observation
import os

/// The recurring rules of the household: those that go on, next one first, and those that are over.
@MainActor @Observable
final class RecurringListModel {
    private enum Source {
        case rules
        case wallets
        case categories
    }

    private var rules: [RecurringRule] = []
    private(set) var wallets: [Wallet] = []
    private(set) var categories: [LedgerCore.Category] = []
    /// What the next occurrences are counted from. It moves on while the screen is open.
    private(set) var today: DayKey
    private var loaded: Set<Source> = []
    // One for each stream: they restart together, and one would clear the failure of another.
    private var failed: Set<Source> = []
    /// Changes to make the view load everything again.
    private(set) var attempt = 0

    @ObservationIgnored let repositories: LedgerRepositories
    @ObservationIgnored let userID: UserID
    @ObservationIgnored let calendar: Calendar
    @ObservationIgnored private let logger = Logger(subsystem: "FamilyLedger", category: "RecurringList")

    init(repositories: LedgerRepositories, userID: UserID, calendar: Calendar = .ledger, now: Date = .now) {
        self.repositories = repositories
        self.userID = userID
        self.calendar = calendar
        today = DayKey(date: now, calendar: calendar)
    }

    /// Also when a stream fails later: it never restarts by itself, so the list would get old.
    var loadFailed: Bool { !failed.isEmpty }

    /// The form copies the wallets and categories when it opens, so all three have to be here.
    var hasLoaded: Bool { loaded == [.rules, .wallets, .categories] && !loadFailed }

    var isEmpty: Bool { rules.isEmpty }

    /// Rules that go on, by their next occurrence. One without any left until its end day is last.
    var activeRules: [RecurringRule] {
        rules
            .filter { !$0.isOver(today: today) }
            .map { (rule: $0, next: $0.nextOccurrence(today: today)?.rawValue ?? "9999-99-99") }
            .sorted { ($0.next, $0.rule.createdAt, $0.rule.id.rawValue) < ($1.next, $1.rule.createdAt, $1.rule.id.rawValue) }
            .map(\.rule)
    }

    /// Stopped rules, and those whose end day has passed. The one that changed last is first.
    var endedRules: [RecurringRule] {
        rules
            .filter { $0.isOver(today: today) }
            .sorted { ($0.updatedAt, $0.id.rawValue) > ($1.updatedAt, $1.id.rawValue) }
    }

    func wallet(id: Wallet.ID) -> Wallet? { wallets.first { $0.id == id } }

    func category(id: LedgerCore.Category.ID) -> LedgerCore.Category? { categories.first { $0.id == id } }

    /// For the form, which has to go by what is stored when it saves.
    func latestVersion(of id: RecurringRule.ID) -> RecurringRule? { rules.first { $0.id == id } }

    func followToday(now: Date = .now) { today = DayKey(date: now, calendar: calendar) }

    func reload() { attempt += 1 }

    // MARK: Texts

    /// How often, and when next or why not.
    func schedule(of rule: RecurringRule) -> String { "\(rule.frequency.title) · \(status(of: rule))" }

    private func status(of rule: RecurringRule) -> String {
        if rule.isArchived { return String(localized: "Stopped", bundle: .module) }
        if let endDay = rule.endDay, endDay < today {
            return String(localized: "Ended \(name(of: endDay))", bundle: .module)
        }
        guard let next = rule.nextOccurrence(today: today) else {
            return String(localized: "No more dates", bundle: .module)
        }
        return next == today
            ? String(localized: "Next: Today", bundle: .module)
            : String(localized: "Next: \(name(of: next))", bundle: .module)
    }

    private func name(of day: DayKey) -> String {
        day.noon(in: calendar).formatted(.dateTime.day().month().year())
    }

    // MARK: Streams

    func observeRules() async {
        await follow(.rules, repositories.recurringRules.rules()) { self.rules = $0 }
    }

    func observeWallets() async {
        await follow(.wallets, repositories.wallets.wallets()) { self.wallets = $0 }
    }

    func observeCategories() async {
        await follow(.categories, repositories.categories.categories()) { self.categories = $0 }
    }

    private func follow<Value: Sendable>(
        _ source: Source, _ stream: AsyncThrowingStream<Value, any Error>, receive: (Value) -> Void
    ) async {
        failed.remove(source)
        do {
            for try await value in stream {
                receive(value)
                loaded.insert(source)
            }
        } catch is CancellationError {
            // The view went away.
        } catch {
            logger.error("Stream of \(String(describing: source), privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            failed.insert(source)
        }
    }
}

extension RecurringRule {
    /// `+₫50.000` for income, `-₫50.000` for expense, as in the list of transactions.
    var signedText: String { kind == .income ? "+" + amount.formatted() : (-amount).formatted() }
}

extension RecurrenceFrequency {
    var title: String {
        switch self {
        case .daily: String(localized: "Every day", bundle: .module)
        case .weekly: String(localized: "Every week", bundle: .module)
        case .monthly: String(localized: "Every month", bundle: .module)
        case .yearly: String(localized: "Every year", bundle: .module)
        }
    }
}
