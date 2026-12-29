import Foundation
import LedgerCore
import Testing
@testable import LedgerFeatures

private let shopping = LedgerCore.Category.ID(rawValue: "shopping")
private let beauty = LedgerCore.Category.ID(rawValue: "beauty")
private let categories = [
    LedgerCore.Category(id: beauty, name: "Beauty", kind: .expense, icon: "scissors", colorHex: "#FF2D55", parentId: shopping),
    LedgerCore.Category(id: shopping, name: "Shopping", kind: .expense, icon: "bag", colorHex: "#FF2D55"),
]
private let december = MonthKey(date: Sample.date(2026, 12, 1), calendar: Sample.calendar)
private let home = Household.ID(rawValue: "home")

private func expense(_ amount: Money, in category: LedgerCore.Category.ID = shopping, on date: Date = Sample.date(2026, 12, 10)) -> LedgerTransaction {
    LedgerTransaction(
        amount: amount, kind: .expense, walletId: Sample.cash.id, categoryId: category, date: date, createdBy: Sample.user
    )
}

/// Every test has defaults of its own, removed at the end.
private final class TestDefaults {
    private let name = UUID().uuidString
    let defaults: UserDefaults

    init() throws { defaults = try #require(UserDefaults(suiteName: name)) }
    deinit { defaults.removePersistentDomain(forName: name) }
}

@MainActor
struct BudgetMonitorTests {
    let store = InMemoryLedgerStore(wallets: [Sample.cash], categories: categories, calendar: Sample.calendar)
    var repositories: LedgerRepositories { .inMemory(store: store) }
    private let storage: TestDefaults

    init() throws { storage = try TestDefaults() }

    /// A model and a monitor as after a launch of the app.
    private func launch(
        _ notifier: InMemoryLocalNotifier, household: Household.ID = home, transactions: (any TransactionRepository)? = nil
    ) -> (model: CurrentBudgetsModel, monitor: BudgetMonitor) {
        let model = CurrentBudgetsModel(
            repositories: LedgerRepositories(
                wallets: repositories.wallets, categories: repositories.categories,
                transactions: transactions ?? repositories.transactions, budgets: repositories.budgets, recurringRules: repositories.recurringRules
            ),
            calendar: Sample.calendar, now: Sample.date(2026, 12, 17)
        )
        return (model, BudgetMonitor(currentBudgets: model, household: household, notifier: notifier, defaults: storage.defaults))
    }

    private func setLimit(_ limit: Money, of category: LedgerCore.Category.ID = shopping, isRemoved: Bool = false) throws {
        try repositories.budgets.save(Budget(categoryId: category, month: december, limit: limit, isRemoved: isRemoved))
    }

    private func spend(_ amount: Money, in category: LedgerCore.Category.ID = shopping) throws -> LedgerTransaction {
        let expense = expense(amount, in: category)
        try repositories.transactions.add(expense)
        return expense
    }

    /// Waits until the model knows the percentage, then checks, as the view does.
    private func check(_ app: (model: CurrentBudgetsModel, monitor: BudgetMonitor), at percent: Int64?, of category: LedgerCore.Category.ID = shopping) async {
        await waitUntil { app.model.budgets != nil && app.model.budgets?.progress[category]?.percent == percent }
        await app.monitor.check()
    }

    @Test func tellsEachLevelOnceInWords() async throws {
        let notifier = InMemoryLocalNotifier()
        let app = launch(notifier)
        try setLimit(1_000)
        try await observing(app.model.observe) {
            _ = try spend(799)
            await check(app, at: 79)
            #expect(notifier.sent.isEmpty)

            _ = try spend(51)
            await check(app, at: 85)
            _ = try spend(149)
            await check(app, at: 99)
            #expect(notifier.sent == [LocalNotification(
                id: "budget.home.shopping.2026-12", title: "Shopping: close to the limit",
                body: "\(Money(850).formatted()) of \(Money(1_000).formatted()) spent, \(Money(150).formatted()) left", group: "budget"
            )])

            _ = try spend(1)
            await check(app, at: 100)
            #expect(notifier.sent.count == 2)
            #expect(notifier.sent.last?.title == "Shopping: limit reached")
            // Takes the place of the one before.
            #expect(notifier.sent.last?.id == notifier.sent.first?.id)

            _ = try spend(500)
            await check(app, at: 150)
            #expect(notifier.sent.count == 2)
        }
    }

    @Test func aJumpTellsOnlyThatTheLimitIsExceeded() async throws {
        let notifier = InMemoryLocalNotifier()
        let app = launch(notifier)
        try setLimit(1_000)
        try await observing(app.model.observe) {
            let large = try spend(1_150)
            await check(app, at: 115)
            #expect(notifier.sent.map(\.title) == ["Shopping: over the limit"])
            #expect(notifier.sent.first?.body == "\(Money(1_150).formatted()) of \(Money(1_000).formatted()) spent, \(Money(150).formatted()) over")

            // Down, up to 80%, and up to the limit again.
            try repositories.transactions.delete(large)
            await check(app, at: 0)
            _ = try spend(800)
            await check(app, at: 80)
            _ = try spend(200)
            await check(app, at: 100)
            // A higher limit that is reached too, and a budget that is removed and set again.
            try setLimit(2_000)
            await check(app, at: 50)
            _ = try spend(1_000)
            await check(app, at: 100)
            try setLimit(2_000, isRemoved: true)
            await check(app, at: nil)
            try setLimit(1_000)
            await check(app, at: 200)
            #expect(notifier.sent.count == 1)
        }
    }

    @Test func aParentAndItsChildAreTwo() async throws {
        let notifier = InMemoryLocalNotifier()
        let app = launch(notifier)
        try setLimit(1_000)
        try setLimit(1_000, of: beauty)
        try await observing(app.model.observe) {
            _ = try spend(1_000, in: beauty)
            await check(app, at: 100)
            #expect(notifier.sent.map(\.title) == ["Beauty: limit reached", "Shopping: limit reached"])
            #expect(Set(notifier.sent.map(\.id)).count == 2)
        }
    }

    /// A limit below what was spent, or an expense from another device while the app was closed.
    @Test func whatIsReachedAlreadyIsToldOnceAlsoAfterALaunch() async throws {
        try setLimit(1_000)
        _ = try spend(900)
        let notifier = InMemoryLocalNotifier()
        for _ in 0..<2 {
            let app = launch(notifier)
            await observing(app.model.observe) { await check(app, at: 90) }
            #expect(notifier.sent.map(\.title) == ["Shopping: close to the limit"])
        }
    }

    @Test func anotherHouseholdHasItsOwnLog() async throws {
        try setLimit(1_000)
        _ = try spend(900)
        let notifier = InMemoryLocalNotifier()
        for household in [home, Household.ID(rawValue: "other"), home] {
            let app = launch(notifier, household: household)
            await observing(app.model.observe) { await check(app, at: 90) }
        }
        #expect(notifier.sent.map(\.id) == ["budget.home.shopping.2026-12", "budget.other.shopping.2026-12"])
    }

    @Test func doesNothingWhileTheBudgetsAreNotKnown() async throws {
        try setLimit(1_000)
        let transactions = ManualTransactionRepository()
        let notifier = InMemoryLocalNotifier()
        let app = launch(notifier, transactions: transactions)
        await observing(app.model.observe) {
            await waitUntil { transactions.isObserved(december) }
            await app.monitor.check()
            #expect(notifier.sent.isEmpty)

            // After a failure too, although the spending was known before.
            transactions.send([expense(100)], in: december)
            await check(app, at: 10)
            transactions.send([expense(1_000)], in: december)
            transactions.finish(december, throwing: TestError())
            await waitUntil { app.model.budgets == nil }
            await app.monitor.check()
            #expect(notifier.sent.isEmpty)
        }
    }

    @Test func aNewMonthIsToldAgain() async throws {
        try setLimit(1_000)
        let transactions = ManualTransactionRepository()
        let notifier = InMemoryLocalNotifier()
        let app = launch(notifier, transactions: transactions)
        await observing(app.model.observe) {
            await waitUntil { transactions.isObserved(december) }
            transactions.send([expense(1_000)], in: december)
            await check(app, at: 100)

            let before = app.monitor.trigger
            app.model.followCurrentMonth(now: Sample.date(2027, 1, 1, hour: 0))
            #expect(app.monitor.trigger != before)
            await app.monitor.check()
            #expect(notifier.sent.count == 1)
        }
        await observing(app.model.observe) {
            await waitUntil { transactions.isObserved(december.next) }
            transactions.send([expense(1_000, on: Sample.date(2027, 1, 1))], in: december.next)
            await check(app, at: 100)
        }
        #expect(notifier.sent.map(\.id) == ["budget.home.shopping.2026-12", "budget.home.shopping.2027-01"])
    }

    @Test func waitsUntilTheUserHasBeenAsked() async throws {
        try setLimit(1_000)
        _ = try spend(900)
        let notifier = InMemoryLocalNotifier(permission: .notDetermined, answer: .allowed)
        let app = launch(notifier)
        await observing(app.model.observe) {
            await check(app, at: 90)
            #expect(notifier.sent.isEmpty)
            #expect(notifier.requestCount == 0)

            await app.monitor.askForPermission()
            #expect(notifier.requestCount == 1)
            #expect(notifier.sent.map(\.title) == ["Shopping: close to the limit"])
        }
    }

    @Test func aRefusalSendsNothingAndLeavesNoOldNews() async throws {
        try setLimit(1_000)
        _ = try spend(900)
        let refusing = InMemoryLocalNotifier(permission: .notDetermined, answer: .denied)
        let app = launch(refusing)
        await observing(app.model.observe) {
            await waitUntil { app.model.budgets != nil }
            await app.monitor.askForPermission()
        }
        #expect(refusing.sent.isEmpty)

        // Allowed later in the Settings app.
        let allowed = InMemoryLocalNotifier()
        let later = launch(allowed)
        try await observing(later.model.observe) {
            await check(later, at: 90)
            #expect(allowed.sent.isEmpty)
            _ = try spend(100)
            await check(later, at: 100)
            #expect(allowed.sent.map(\.title) == ["Shopping: limit reached"])
        }
    }

    @Test func overlappingChecksTellOnce() async throws {
        try setLimit(1_000)
        _ = try spend(900)
        let notifier = InMemoryLocalNotifier()
        let app = launch(notifier)
        await observing(app.model.observe) {
            await waitUntil { app.model.budgets != nil }
            notifier.holdPermission()
            let checks = (0..<2).map { _ in Task { await app.monitor.check() } }
            await waitUntil { notifier.heldCount == 2 }
            notifier.releasePermission()
            for check in checks { await check.value }
            #expect(notifier.sent.count == 1)
        }
    }

    /// The month changes while the system is asked: December's budgets must not count for January.
    @Test func aMonthThatChangesDuringACheckTellsNothing() async throws {
        try setLimit(1_000)
        _ = try spend(900)
        let notifier = InMemoryLocalNotifier()
        let app = launch(notifier)
        await observing(app.model.observe) {
            await waitUntil { app.model.budgets != nil }
            notifier.holdPermission()
            let check = Task { await app.monitor.check() }
            await waitUntil { notifier.heldCount == 1 }
            app.model.followCurrentMonth(now: Sample.date(2027, 1, 1, hour: 0))
            notifier.releasePermission()
            await check.value
            #expect(notifier.sent.isEmpty)
        }
        // Nor does it count as told.
        let next = launch(notifier)
        await observing(next.model.observe) { await self.check(next, at: 90) }
        #expect(notifier.sent.count == 1)
    }

    @Test func recognizesItsOwnNotifications() {
        #expect(BudgetMonitor.isAlert("budget.home.shopping.2026-12"))
        #expect(!BudgetMonitor.isAlert("budgets"))
        #expect(!BudgetMonitor.isAlert("reminder.1"))
    }
}

private extension Money {
    init(_ amount: Int64) { self.init(minorUnits: amount) }
}
