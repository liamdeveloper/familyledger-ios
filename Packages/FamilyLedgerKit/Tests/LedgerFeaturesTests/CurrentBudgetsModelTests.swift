import Foundation
import LedgerCore
import Testing
@testable import LedgerFeatures

private let shopping = LedgerCore.Category.ID(rawValue: "shopping")
private let beauty = LedgerCore.Category.ID(rawValue: "beauty")
private let categories = [
    LedgerCore.Category(id: shopping, name: "Shopping", kind: .expense, icon: "bag", colorHex: "#FF2D55"),
    LedgerCore.Category(id: beauty, name: "Beauty", kind: .expense, icon: "scissors", colorHex: "#FF2D55", parentId: shopping),
]
private let december = MonthKey(date: Sample.date(2026, 12, 1), calendar: Sample.calendar)
private let january = december.next

private func expense(_ id: String, _ amount: Money, in category: LedgerCore.Category.ID = shopping, on date: Date = Sample.date(2026, 12, 10)) -> LedgerTransaction {
    LedgerTransaction(
        id: .init(rawValue: id), amount: amount, kind: .expense, walletId: Sample.cash.id, categoryId: category,
        date: date, createdBy: Sample.user, createdAt: date, updatedAt: date
    )
}

/// Holds the call that opens the stream of one month until `release()`, so a test can act in between.
private final class HeldTransactionRepository: TransactionRepository {
    let manual = ManualTransactionRepository()
    private let held: MonthKey
    private let gate = DispatchSemaphore(value: 0)

    init(holding month: MonthKey) { held = month }

    func transactions(in month: MonthKey) -> AsyncThrowingStream<[LedgerTransaction], any Error> {
        let stream = manual.transactions(in: month)
        if month == held { _ = gate.wait(timeout: .now() + 2) }
        return stream
    }

    func release() { gate.signal() }

    func add(_ transaction: LedgerTransaction) throws { throw TestError() }
    func update(_ transaction: LedgerTransaction, replacing old: LedgerTransaction) throws { throw TestError() }
    func delete(_ transaction: LedgerTransaction) throws { throw TestError() }
}

@MainActor
struct CurrentBudgetsModelTests {
    let store = InMemoryLedgerStore(wallets: [Sample.cash], categories: categories, calendar: Sample.calendar)
    var repositories: LedgerRepositories { .inMemory(store: store) }

    private func makeModel(
        budgets: (any BudgetRepository)? = nil, categories: (any CategoryRepository)? = nil,
        transactions: (any TransactionRepository)? = nil
    ) -> CurrentBudgetsModel {
        CurrentBudgetsModel(
            repositories: LedgerRepositories(
                wallets: repositories.wallets,
                categories: categories ?? repositories.categories,
                transactions: transactions ?? repositories.transactions,
                budgets: budgets ?? repositories.budgets, recurringRules: repositories.recurringRules
            ),
            calendar: Sample.calendar, now: Sample.date(2026, 12, 17)
        )
    }

    @Test func countsTheBudgetsOfWhichNothingIsLeft() async throws {
        try repositories.budgets.save(Budget(categoryId: shopping, month: december, limit: 1_000))
        try repositories.budgets.save(Budget(categoryId: beauty, month: december, limit: 500))
        let model = makeModel()
        try await observing(model.observe) {
            await waitUntil { model.budgets != nil }
            #expect(model.exceededCount == 0)

            try repositories.transactions.add(expense("a", 499, in: beauty))
            // Another month.
            try repositories.transactions.add(expense("b", 9_000, on: Sample.date(2026, 11, 30)))
            await waitUntil { model.budgets?.progress[beauty]?.percent == 99 }
            #expect(model.exceededCount == 0)

            // Only the child, then its parent too.
            try repositories.transactions.add(expense("c", 1, in: beauty))
            await waitUntil { model.exceededCount == 1 }
            let last = expense("d", 500)
            try repositories.transactions.add(last)
            await waitUntil { model.exceededCount == 2 }
            try repositories.transactions.delete(last)
            await waitUntil { model.exceededCount == 1 }

            // A higher limit, a lower one, and none.
            try repositories.budgets.save(Budget(categoryId: beauty, month: december, limit: 501))
            await waitUntil { model.exceededCount == 0 }
            try repositories.budgets.save(Budget(categoryId: beauty, month: december, limit: 100))
            await waitUntil { model.exceededCount == 1 }
            try repositories.budgets.save(Budget(categoryId: beauty, month: december, limit: 100, isRemoved: true))
            await waitUntil { model.exceededCount == 0 }
        }
    }

    @Test(arguments: 0..<3)
    func waitsForAllThreeStreams(last: Int) async {
        let budgets = ManualBudgetRepository()
        let manualCategories = ManualCategoryRepository()
        let transactions = ManualTransactionRepository()
        let model = makeModel(budgets: budgets, categories: manualCategories, transactions: transactions)
        let sends = [
            { budgets.stream.send([Budget(categoryId: shopping, month: december, limit: 1)]) },
            { manualCategories.stream.send(categories) },
            { transactions.send([expense("a", 1)], in: december) },
        ]
        await observing(model.observe) {
            await waitUntil { budgets.stream.isObserved && manualCategories.stream.isObserved && transactions.isObserved(december) }
            for index in sends.indices where index != last { sends[index]() }
            try? await Task.sleep(for: .milliseconds(30))
            #expect(model.budgets == nil)
            #expect(model.exceededCount == 0)
            sends[last]()
            await waitUntil { model.exceededCount == 1 }
        }
    }

    @Test func movesToANewMonth() async throws {
        try repositories.budgets.save(Budget(categoryId: shopping, month: december, limit: 1_000))
        let transactions = ManualTransactionRepository()
        let model = makeModel(transactions: transactions)
        await observing(model.observe) {
            await waitUntil { transactions.isObserved(december) }
            transactions.send([expense("a", 1_000)], in: december)
            await waitUntil { model.exceededCount == 1 }

            // Still December: nothing is loaded again.
            let load = model.load
            model.followCurrentMonth(now: Sample.date(2026, 12, 31, hour: 23))
            #expect(model.load == load)
            #expect(model.exceededCount == 1)

            model.followCurrentMonth(now: Sample.date(2027, 1, 1, hour: 0))
            #expect(model.month == january)
            #expect(model.load != load)
            #expect(model.exceededCount == 0)

            // Late values of December do not count for January, whose own are not here yet.
            transactions.send([expense("a", 2_000)], in: december)
            await observing(model.observe) {
                await waitUntil { transactions.isObserved(january) }
                try? await Task.sleep(for: .milliseconds(30))
                #expect(model.budgets == nil)
                transactions.send([expense("b", 1_100, on: Sample.date(2027, 1, 1))], in: january)
                await waitUntil { model.exceededCount == 1 }
                #expect(model.budgets?.progress[shopping]?.percent == 110)
            }
        }
    }

    @Test func aMonthThatBeginsWhileTheStreamsOpenHasOnlyItsOwnSpending() async throws {
        try repositories.budgets.save(Budget(categoryId: shopping, month: december, limit: 1_000))
        let transactions = HeldTransactionRepository(holding: december)
        let model = makeModel(transactions: transactions)
        await observing(model.observe) {
            await waitUntil { transactions.manual.isObserved(december) }
            model.followCurrentMonth(now: Sample.date(2027, 1, 1, hour: 0))
            transactions.manual.send([expense("a", 1_000)], in: december)
            transactions.release()

            await observing(model.observe) {
                await waitUntil { transactions.manual.isObserved(january) }
                try? await Task.sleep(for: .milliseconds(30))
                #expect(model.budgets == nil)
                transactions.manual.send([expense("b", 1_100, on: Sample.date(2027, 1, 1))], in: january)
                await waitUntil { model.budgets?.progress[shopping]?.percent == 110 }
            }
        }
    }

    @Test func aLateFailureOfTheMonthBeforeDoesNotHideTheNumber() async throws {
        try repositories.budgets.save(Budget(categoryId: shopping, month: december, limit: 1_000))
        let transactions = ManualTransactionRepository()
        let model = makeModel(transactions: transactions)
        await observing(model.observe) {
            await waitUntil { transactions.isObserved(december) }
            model.followCurrentMonth(now: Sample.date(2027, 1, 1, hour: 0))
            await observing(model.observe) {
                await waitUntil { transactions.isObserved(january) }
                transactions.send([expense("b", 1_000, on: Sample.date(2027, 1, 1))], in: january)
                await waitUntil { model.exceededCount == 1 }

                transactions.finish(december, throwing: TestError())
                try? await Task.sleep(for: .milliseconds(30))
                #expect(model.exceededCount == 1)
            }
        }
    }

    @Test func aFailureHidesTheNumberUntilTheNextTry() async throws {
        try repositories.budgets.save(Budget(categoryId: shopping, month: december, limit: 1_000))
        let transactions = ManualTransactionRepository()
        let model = makeModel(transactions: transactions)
        try await observing(model.observe) {
            await waitUntil { transactions.isObserved(december) }
            transactions.send([expense("a", 1_000)], in: december)
            await waitUntil { model.exceededCount == 1 }

            transactions.finish(december, throwing: TestError())
            await waitUntil { model.budgets == nil }
            // The other streams go on, but the spending would be out of date.
            try repositories.budgets.save(Budget(categoryId: shopping, month: december, limit: 900))
            try? await Task.sleep(for: .milliseconds(30))
            #expect(model.budgets == nil)
        }

        let load = model.load
        model.followCurrentMonth(now: Sample.date(2026, 12, 17))
        #expect(model.load != load)
        await observing(model.observe) {
            // Until the new stream is there, `send` reaches the one that has finished.
            await waitUntil {
                transactions.send([expense("a", 1_000)], in: december)
                return model.exceededCount == 1
            }
        }
    }
}
