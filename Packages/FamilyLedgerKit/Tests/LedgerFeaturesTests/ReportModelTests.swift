import Foundation
import LedgerCore
import Testing
@testable import LedgerFeatures

private func transaction(_ id: String, _ amount: Money, kind: TransactionKind = .expense, date: Date) -> LedgerTransaction {
    LedgerTransaction(
        id: .init(rawValue: id), amount: amount, kind: kind, walletId: Sample.cash.id,
        categoryId: .init(rawValue: kind.rawValue), date: date, createdBy: Sample.user
    )
}

@MainActor
struct ReportModelTests {
    let store = InMemoryLedgerStore(wallets: [Sample.cash], calendar: Sample.calendar)
    var repositories: LedgerRepositories { .inMemory(store: store) }

    private func makeModel(_ repository: (any TransactionRepository)? = nil) -> ReportModel {
        ReportModel(repository: repository ?? repositories.transactions, calendar: Sample.calendar, now: Sample.date(2026, 12, 17))
    }

    @Test func totalsFollowTheSelectedMonth() async throws {
        try repositories.transactions.add(transaction("a", 45_000, date: Sample.date(2026, 12, 3)))
        try repositories.transactions.add(transaction("b", 500_000, kind: .income, date: Sample.date(2026, 12, 31, hour: 23)))
        try repositories.transactions.add(transaction("c", 70_000, date: Sample.date(2026, 11, 30, hour: 23)))
        let model = makeModel()
        #expect(!model.hasLoaded)

        await observing(model.observeTransactions) {
            await waitUntil { model.hasLoaded }
        }
        #expect(model.summary == MonthSummary(income: 500_000, expense: 45_000))

        model.showPreviousMonth()
        #expect(!model.hasLoaded)
        await observing(model.observeTransactions) {
            await waitUntil { model.hasLoaded }
        }
        #expect(model.summary == MonthSummary(expense: 70_000))

        model.showNextMonth()
        model.showNextMonth()
        #expect(model.month == MonthKey(year: 2027, month: 1))
        await observing(model.observeTransactions) {
            await waitUntil { model.hasLoaded }
        }
        #expect(model.isEmpty)
    }

    @Test func totalsFollowAddedEditedAndDeletedTransactions() async throws {
        let model = makeModel()
        let lunch = transaction("a", 45_000, date: Sample.date(2026, 12, 3))
        var edited = lunch
        edited.amount = 60_000

        try await observing(model.observeTransactions) {
            await waitUntil { model.hasLoaded }
            #expect(model.isEmpty)
            try repositories.transactions.add(lunch)
            await waitUntil { model.summary.expense == 45_000 }
            try repositories.transactions.update(edited, replacing: lunch)
            await waitUntil { model.summary.expense == 60_000 }
            try repositories.transactions.delete(edited)
            await waitUntil { model.isEmpty }
        }
    }

    /// The two tabs show the same totals for a month, but each keeps its own month.
    @Test func agreesWithTheTransactionsTabButKeepsItsOwnMonth() async throws {
        try repositories.transactions.add(transaction("a", 45_000, date: Sample.date(2026, 12, 3)))
        try repositories.transactions.add(transaction("b", 20_000, kind: .income, date: Sample.date(2026, 12, 4)))
        let report = makeModel()
        let list = TransactionListModel(repositories: repositories, userID: Sample.user, calendar: Sample.calendar, now: Sample.date(2026, 12, 17))

        await observing(report.observeTransactions) {
            await observing(list.observeTransactions) {
                await waitUntil { report.hasLoaded && list.hasLoaded }
            }
        }
        #expect(report.summary == list.summary)
        #expect(report.summary.net == -25_000)

        report.showPreviousMonth()
        #expect(report.month == MonthKey(year: 2026, month: 11))
        #expect(list.month == MonthKey(year: 2026, month: 12))
    }

    @Test func ignoresLateValuesOfThePreviousMonth() async throws {
        let model = makeModel()

        try await observing(model.observeTransactions) {
            await waitUntil { model.hasLoaded }
            model.showNextMonth()
            try repositories.transactions.add(transaction("a", 45_000, date: Sample.date(2026, 12, 3)))
            try await Task.sleep(for: .milliseconds(50))
        }

        #expect(!model.hasLoaded)
        #expect(model.isEmpty)
    }

    @Test func failureOfOneMonthDoesNotStickToTheNext() async {
        let model = makeModel(RecoveringTransactionRepository(store: store))
        await model.observeTransactions()
        #expect(model.loadFailed)
        #expect(!model.hasLoaded)

        model.showNextMonth()
        await observing(model.observeTransactions) {
            await waitUntil { model.hasLoaded }
        }
        #expect(!model.loadFailed)
    }

    @Test func ignoresALateFailureOfThePreviousMonth() async {
        let repository = ManualTransactionRepository()
        let model = makeModel(repository)
        let december = model.month
        let observation = Task { await model.observeTransactions() }
        await waitUntil { repository.isObserved(december) }

        model.showNextMonth()
        repository.finish(december, throwing: TestError())
        await observation.value

        #expect(!model.loadFailed)
    }

    @Test func followsTheNewMonthOnlyFromTheCurrentOne() {
        let model = makeModel()
        model.followCurrentMonth(now: Sample.date(2027, 1, 1))
        #expect(model.month == MonthKey(year: 2027, month: 1))

        model.showPreviousMonth()
        model.followCurrentMonth(now: Sample.date(2027, 2, 1))
        #expect(model.month == MonthKey(year: 2026, month: 12))
    }
}

/// Fails to load the first time, then works like the fake over `store`.
private struct RecoveringTransactionRepository: TransactionRepository {
    let store: InMemoryLedgerStore
    let failing = FailingFirst()

    func transactions(in month: MonthKey) -> AsyncThrowingStream<[LedgerTransaction], any Error> {
        failing.stream { InMemoryTransactionRepository(store: store).transactions(in: month) }
    }

    func add(_ transaction: LedgerTransaction) throws { throw TestError() }
    func update(_ transaction: LedgerTransaction, replacing old: LedgerTransaction) throws { throw TestError() }
    func delete(_ transaction: LedgerTransaction) throws { throw TestError() }
}
