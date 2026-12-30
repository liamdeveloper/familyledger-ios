import Foundation
import LedgerCore
import Synchronization
import Testing
@testable import LedgerFeatures

private func day(_ rawValue: String) -> DayKey {
    DayKey(rawValue: rawValue) ?? DayKey(date: .distantPast, calendar: Sample.calendar)
}

private func rule(
    _ id: String = "rent", from start: String, to end: String? = nil, last: String? = nil,
    every frequency: RecurrenceFrequency = .daily, amount: Money = 100, wallet: Wallet.ID = Sample.cash.id,
    category: String = "food", isArchived: Bool = false
) -> RecurringRule {
    RecurringRule(
        id: .init(rawValue: id), amount: amount, kind: .expense, walletId: wallet, categoryId: .init(rawValue: category),
        frequency: frequency, startDay: day(start), endDay: end.map(day), lastOccurrence: last.map(day),
        isArchived: isArchived, createdBy: UserID(rawValue: "author")
    )
}

/// Rules the test sends itself. Notes what is recorded without changing them, like a rule that
/// arrives late, and can fail like the fake does for a wallet that is gone.
private final class ManualRules: RecurringRuleRepository {
    private struct State {
        var attempts: [String] = []
        var failing: Set<String> = []
    }

    private let state = Mutex(State())
    let stream = ManualStream<[RecurringRule]>()

    /// Every call of `record`, also the ones that failed.
    var attempts: [String] { state.withLock { $0.attempts } }
    func fail(_ id: String) { state.withLock { _ = $0.failing.insert(id) } }

    func rules() -> AsyncThrowingStream<[RecurringRule], any Error> { stream.make() }
    func add(_ rule: RecurringRule) throws { throw TestError() }
    func update(_ rule: RecurringRule, replacing old: RecurringRule) throws { throw TestError() }
    func stop(_ id: RecurringRule.ID, at date: Date) throws { throw TestError() }
    func record(_ day: DayKey, of rule: RecurringRule, createdBy user: UserID, at date: Date) throws {
        let id = RecurringOccurrence(ruleId: rule.id, day: day).transactionId.rawValue
        try state.withLock { state in
            state.attempts.append(id)
            if state.failing.contains(id) { throw TestError() }
        }
    }
}

/// The app is opened on 2 January 2027.
@MainActor
struct RecurringRunnerTests {
    /// The clock of the device. A class, so a test can move it on.
    private final class Clock {
        var now = Sample.date(2027, 1, 2, hour: 8)
    }

    private let clock = Clock()
    private let hidden = Wallet(id: .init(rawValue: "old"), name: "Old", icon: "card", initialBalance: 0, isArchived: true)

    private func makeRunner(_ repository: any RecurringRuleRepository) -> RecurringRunner {
        RecurringRunner(repository: repository, userID: Sample.user, calendar: Sample.calendar, now: { [clock] in clock.now })
    }

    private func makeStore(_ rules: [RecurringRule]) -> InMemoryLedgerStore {
        InMemoryLedgerStore(wallets: [Sample.cash, Sample.bank, hidden], rules: rules, calendar: Sample.calendar)
    }

    private func transactions(_ store: InMemoryLedgerStore, _ year: Int, _ month: Int) async throws -> [LedgerTransaction] {
        let month = MonthKey(date: Sample.date(year, month, 1), calendar: Sample.calendar)
        var iterator = InMemoryTransactionRepository(store: store).transactions(in: month).makeAsyncIterator()
        return try await iterator.next() ?? []
    }

    private func balance(_ store: InMemoryLedgerStore, _ id: Wallet.ID = Sample.cash.id) async throws -> Money? {
        var iterator = InMemoryWalletRepository(store: store).wallets().makeAsyncIterator()
        return try await iterator.next()?.first { $0.id == id }?.balance
    }

    private func rules(_ store: InMemoryLedgerStore) async throws -> [RecurringRule] {
        var iterator = InMemoryRecurringRuleRepository(store: store).rules().makeAsyncIterator()
        return try await iterator.next() ?? []
    }

    /// Lets the runner follow `store` until the rule `id` is recorded up to `last`. By then every rule
    /// that was there from the beginning has had its turn.
    private func open(_ store: InMemoryLedgerStore, until last: String, of id: String = "rent", during body: (RecurringRunner) async throws -> Void = { _ in }) async throws {
        let runner = makeRunner(InMemoryRecurringRuleRepository(store: store))
        try await observing(runner.observe) {
            for _ in 0..<200 {
                if try await rules(store).contains(where: { $0.id.rawValue == id && $0.lastOccurrence == day(last) }) { break }
                try await Task.sleep(for: .milliseconds(10))
            }
            try await body(runner)
        }
    }

    // MARK: Catching up

    @Test func openingTheAppRecordsMissedDaysInOrder() async throws {
        let store = makeStore([rule(from: "2026-12-30")])
        try await open(store, until: "2027-01-02")

        #expect(try await transactions(store, 2026, 12).map(\.id.rawValue) == ["rent_2026-12-31", "rent_2026-12-30"])
        let january = try await transactions(store, 2027, 1)
        #expect(january.map(\.id.rawValue) == ["rent_2027-01-02", "rent_2027-01-01"])
        #expect(january.first?.date == Sample.date(2027, 1, 2, hour: 12))
        #expect(january.first?.createdBy == Sample.user)
        #expect(january.first?.createdAt == clock.now)
        #expect(try await balance(store) == 100_000 - 400)
    }

    /// `isOver` is true by then, but the last day was never recorded.
    @Test func aDayMissedBeforeTheRuleEndedIsRecorded() async throws {
        clock.now = Sample.date(2027, 2, 2)
        let store = makeStore([rule(from: "2026-12-31", to: "2027-01-31", last: "2026-12-31", every: .monthly)])
        try await open(store, until: "2027-01-31")
        #expect(try await transactions(store, 2027, 1).map(\.id.rawValue) == ["rent_2027-01-31"])
    }

    @Test func aWholeYearIsCaughtUp() async throws {
        clock.now = Sample.date(2027, 12, 31)
        let store = makeStore([rule(from: "2027-01-01")])
        try await open(store, until: "2027-12-31")
        #expect(try await balance(store) == 100_000 - 36_500)
    }

    @Test func onlyRulesThatGoOnAreRecorded() async throws {
        let store = makeStore([
            rule("stopped", from: "2026-12-30", isArchived: true), rule("later", from: "2027-01-03"),
            rule("done", from: "2026-12-30", last: "2027-01-02"), rule("hidden", from: "2027-01-02", wallet: hidden.id, category: "secret"),
        ])
        try await open(store, until: "2027-01-02", of: "hidden")
        #expect(try await balance(store, hidden.id) == -100)
        #expect(try await balance(store) == 100_000)
    }

    // MARK: When it runs

    @Test func aNewRuleIsRecordedAtOnce() async throws {
        let store = makeStore([])
        let runner = makeRunner(InMemoryRecurringRuleRepository(store: store))
        try await observing(runner.observe) {
            try InMemoryRecurringRuleRepository(store: store).add(rule(from: "2027-01-02"))
            for _ in 0..<200 where try await transactions(store, 2027, 1).isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        }
        #expect(try await transactions(store, 2027, 1).map(\.id.rawValue) == ["rent_2027-01-02"])
    }

    @Test func aNewDayIsRecordedWhenTheAppComesBack() async throws {
        let store = makeStore([rule(from: "2027-01-02")])
        try await open(store, until: "2027-01-02") { runner in
            clock.now = Sample.date(2027, 1, 3, hour: 0)
            runner.resume()
            let recorded = try await transactions(store, 2027, 1)
            #expect(recorded.count == 2)
        }
    }

    @Test func aFailedStreamIsReadAgainWhenTheAppComesBack() async {
        let repository = ManualRules()
        let runner = makeRunner(repository)
        await observing(runner.observe) {
            await waitUntil { repository.stream.isObserved }
            runner.resume()
            #expect(runner.attempt == 0)
            repository.stream.fail()
            // `resume` does nothing until the failure has arrived.
            await waitUntil {
                runner.resume()
                return runner.attempt == 1
            }
            runner.resume()
            #expect(runner.attempt == 1)
        }
    }

    // MARK: Never twice

    /// The rules still say that nothing was recorded: a late version, or one the server restored
    /// after rejecting the day.
    @Test func anOldVersionOfTheRuleRecordsNothingAgain() async {
        let repository = ManualRules()
        let runner = makeRunner(repository)
        await observing(runner.observe) {
            await waitUntil { repository.stream.isObserved }
            repository.stream.send([rule(from: "2027-01-01")])
            await waitUntil { !repository.attempts.isEmpty }
            runner.run()
            runner.resume()
            // The second rule shows that the new list has arrived.
            repository.stream.send([rule(from: "2027-01-01"), rule("other", from: "2027-01-02")])
            await waitUntil { repository.attempts.count >= 3 }
        }
        #expect(repository.attempts == ["rent_2027-01-01", "rent_2027-01-02", "other_2027-01-02"])
    }

    @Test func aDeletedTransactionDoesNotComeBack() async throws {
        let store = makeStore([rule(from: "2027-01-01")])
        try await open(store, until: "2027-01-02") { runner in
            let first = try #require(try await transactions(store, 2027, 1).last)
            try InMemoryTransactionRepository(store: store).delete(first)
            runner.resume()
        }
        // And after another launch, which records a new rule.
        try InMemoryRecurringRuleRepository(store: store).add(rule("other", from: "2027-01-02"))
        try await open(store, until: "2027-01-02", of: "other")
        #expect(try await Set(transactions(store, 2027, 1).map(\.id.rawValue)) == ["rent_2027-01-02", "other_2027-01-02"])
        #expect(try await balance(store) == 100_000 - 200)
    }

    /// Later days would move `lastOccurrence` past the one that is missing.
    @Test func aFailureHoldsBackLaterDaysOfThatRuleOnly() async {
        let repository = ManualRules()
        repository.fail("rent_2027-01-01")
        let runner = makeRunner(repository)
        await observing(runner.observe) {
            await waitUntil { repository.stream.isObserved }
            repository.stream.send([rule(from: "2026-12-31"), rule("other", from: "2027-01-02")])
            await waitUntil { repository.attempts.count >= 3 }
        }
        #expect(repository.attempts == ["rent_2026-12-31", "rent_2027-01-01", "other_2027-01-02"])
    }

    // MARK: With other screens

    /// The form was opened before midnight, for a rule that starts on the new day.
    @Test func anOccurrenceRecordedBehindTheFormLocksTheDaysOnly() async throws {
        let opened = rule(from: "2027-01-02")
        let store = makeStore([opened])
        let repository = InMemoryRecurringRuleRepository(store: store)
        try await open(store, until: "2027-01-02")
        let stored = try #require(try await rules(store).first)
        #expect(stored.lastOccurrence != nil)

        func form(_ change: (RecurringEditorModel) -> Void) -> RecurringEditorModel.SaveOutcome {
            let model = RecurringEditorModel(
                mode: .edit(opened), wallets: [Sample.cash],
                categories: [.init(id: .init(rawValue: "food"), name: "Food", kind: .expense, icon: "food", colorHex: "#FF9500")],
                repository: repository, userID: Sample.user, latestVersion: { _ in stored },
                calendar: Sample.calendar, now: Sample.date(2027, 1, 1, hour: 23)
            )
            change(model)
            return model.save(now: clock.now)
        }
        #expect(form { $0.frequency = .weekly } == .outdated)
        #expect(form { $0.startDay = day("2027-01-05") } == .outdated)
        #expect(form { $0.amountText = "250" } == .saved)
        let edited = try #require(try await rules(store).first)
        #expect(edited.amount == 250)
        #expect(edited.lastOccurrence == day("2027-01-02"))
        // What is recorded already keeps the old amount.
        #expect(try await transactions(store, 2027, 1).map(\.amount) == [100])
    }

    @Test func editingARecordedTransactionKeepsItsOccurrence() async throws {
        let store = makeStore([rule(from: "2027-01-02")])
        try await open(store, until: "2027-01-02")
        let recorded = try #require(try await transactions(store, 2027, 1).first)
        let model = TransactionEditorModel(
            mode: .edit(recorded), wallets: [Sample.cash],
            categories: [.init(id: .init(rawValue: "food"), name: "Food", kind: .expense, icon: "food", colorHex: "#FF9500")],
            repository: InMemoryTransactionRepository(store: store), userID: Sample.user, latestVersion: { _ in recorded }
        )
        model.amountText = "250"
        model.date = Sample.date(2026, 12, 15)
        #expect(model.save() == .saved)

        let edited = try #require(try await transactions(store, 2026, 12).first)
        #expect(edited.id == recorded.id)
        #expect(edited.occurrence == RecurringOccurrence(ruleId: .init(rawValue: "rent"), day: day("2027-01-02")))
        #expect(edited.amount == 250)
    }

    /// Only the current month counts, however many days are caught up.
    @Test(arguments: [("2027-01-02", 0), ("2027-02-01", 1)])
    func budgetsTellAboutMissedDaysOfThisMonthOnly(today: String, expected: Int) async throws {
        clock.now = day(today).noon(in: Sample.calendar)
        let food = LedgerCore.Category(id: .init(rawValue: "food"), name: "Food", kind: .expense, icon: "food", colorHex: "#FF9500")
        let start = expected == 0 ? "2026-12-28" : "2027-02-01"
        let store = InMemoryLedgerStore(
            wallets: [Sample.cash], categories: [food],
            budgets: [Budget(categoryId: food.id, month: day("2026-12-01").month, limit: 300, isRemoved: false)],
            rules: [rule(from: start, to: expected == 0 ? "2026-12-31" : nil, amount: 400)], calendar: Sample.calendar
        )
        let defaultsName = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: defaultsName))
        defer { defaults.removePersistentDomain(forName: defaultsName) }
        let notifier = InMemoryLocalNotifier(permission: .allowed)
        let budgets = CurrentBudgetsModel(repositories: .inMemory(store: store), calendar: Sample.calendar, now: clock.now)
        let monitor = BudgetMonitor(currentBudgets: budgets, household: .init(rawValue: "home"), notifier: notifier, defaults: defaults)
        try await open(store, until: expected == 0 ? "2026-12-31" : today)
        await observing(budgets.observe) {
            await waitUntil { budgets.budgets != nil }
            await monitor.check()
        }
        #expect(notifier.sent.count == expected)
    }
}
