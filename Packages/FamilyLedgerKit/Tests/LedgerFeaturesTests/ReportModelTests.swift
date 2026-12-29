import Foundation
import LedgerCore
import SwiftUI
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

    private func makeModel(
        _ transactions: (any TransactionRepository)? = nil, categories: (any CategoryRepository)? = nil
    ) -> ReportModel {
        ReportModel(
            repositories: LedgerRepositories(
                wallets: repositories.wallets,
                categories: categories ?? repositories.categories,
                transactions: transactions ?? repositories.transactions,
                budgets: repositories.budgets, recurringRules: repositories.recurringRules
            ),
            calendar: Sample.calendar, now: Sample.date(2026, 12, 17)
        )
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

    // MARK: By category

    private func category(_ id: String, kind: TransactionKind = .expense, parent: String? = nil) -> LedgerCore.Category {
        LedgerCore.Category(
            id: .init(rawValue: id), name: id, kind: kind, icon: "bag", colorHex: "#FF2D55",
            parentId: parent.map(LedgerCore.Category.ID.init(rawValue:))
        )
    }

    @Test func totalsDoNotWaitForTheCategories() async throws {
        try repositories.categories.add(category("expense"))
        try repositories.categories.add(category("income", kind: .income))
        try repositories.transactions.add(transaction("a", 45_000, date: Sample.date(2026, 12, 3)))
        try repositories.transactions.add(transaction("b", 20_000, kind: .income, date: Sample.date(2026, 12, 4)))
        let model = makeModel()

        await observing(model.observeTransactions) {
            await waitUntil { model.hasLoaded }
            #expect(!model.hasLoadedCategories)
            #expect(model.summary == MonthSummary(income: 20_000, expense: 45_000))

            await observing(model.observeCategories) {
                await waitUntil { model.hasLoadedCategories }
            }
        }
        #expect(model.kind == .expense)
        #expect(model.entries.map(\.category?.name) == ["expense"])
        model.kind = .income
        #expect(model.entries.map(\.category?.name) == ["income"])
        #expect(model.entries.map(\.total) == [20_000])
    }

    @Test func categoryFailureKeepsTheTotalsAndEndsWithTheNextLoad() async throws {
        try repositories.categories.add(category("expense"))
        try repositories.transactions.add(transaction("a", 45_000, date: Sample.date(2026, 12, 3)))
        let model = makeModel(categories: RecoveringCategoryRepository(store: store))
        await observing(model.observeTransactions) {
            await waitUntil { model.hasLoaded }
        }

        await model.observeCategories()
        #expect(model.categoriesFailed)
        #expect(!model.hasLoadedCategories)
        #expect(!model.loadFailed)
        #expect(model.summary.expense == 45_000)

        await observing(model.observeCategories) {
            await waitUntil { model.hasLoadedCategories }
        }
        #expect(!model.categoriesFailed)
        #expect(model.entries.map(\.category?.name) == ["expense"])
    }

    /// Also when the month before has another number of days.
    @Test func daysFollowTheMonthAndTheKindWithoutCategories() async throws {
        try repositories.transactions.add(transaction("a", 45_000, date: Sample.date(2026, 11, 30)))
        try repositories.transactions.add(transaction("b", 70_000, date: Sample.date(2026, 12, 31)))
        try repositories.transactions.add(transaction("c", 20_000, kind: .income, date: Sample.date(2026, 12, 4)))
        let model = makeModel()
        await observing(model.observeTransactions) {
            await waitUntil { model.hasLoaded }
        }
        #expect(!model.hasLoadedCategories)
        #expect(model.days.count == 31)
        #expect(model.days.last?.total == 70_000)
        model.kind = .income
        #expect(model.days.filter { $0.total > .zero }.map(\.day) == [4])

        model.kind = .expense
        model.showPreviousMonth()
        await observing(model.observeTransactions) {
            await waitUntil { model.hasLoaded }
        }
        #expect(model.days.count == 30)
        #expect(model.days.last?.total == 45_000)
    }

    /// Reports always use the parents of today, also for months in the past.
    @Test func movingACategoryToAnotherParentChangesOldMonths() async throws {
        for name in ["health", "shopping"] { try repositories.categories.add(category(name)) }
        // `transaction` records in the category called "expense".
        try repositories.categories.add(category("expense", parent: "shopping"))
        try repositories.transactions.add(transaction("a", 45_000, date: Sample.date(2026, 11, 3)))
        let model = makeModel()
        model.showPreviousMonth()

        try await observing(model.observeTransactions) {
            try await observing(model.observeCategories) {
                await waitUntil { model.hasLoaded && model.hasLoadedCategories }
                #expect(model.entries.map(\.category?.name) == ["shopping"])
                #expect(model.entries.first?.children.map(\.category.name) == ["expense"])

                try repositories.categories.update(category("expense", parent: "health"))
                await waitUntil { model.entries.first?.category?.name == "health" }
                #expect(model.entries.count == 1)
            }
        }
    }
}

struct ReportSliceTests {
    /// Categories "0", "1"… with 100, 99… in each.
    private func entries(_ count: Int) -> [MonthlyReport.Entry] {
        let categories = (0..<count).map {
            LedgerCore.Category(id: .init(rawValue: "\($0)"), name: "\($0)", kind: .expense, icon: "bag", colorHex: "#FF2D55")
        }
        let transactions = categories.enumerated().map { index, category in
            LedgerTransaction(
                amount: Money(minorUnits: Int64(100 - index)), kind: .expense, walletId: Sample.cash.id,
                categoryId: category.id, date: .now, createdBy: Sample.user
            )
        }
        return MonthlyReport(
            transactions: transactions, categories: categories,
            month: MonthKey(date: .now, calendar: Sample.calendar), calendar: Sample.calendar
        ).entries(of: .expense)
    }

    @Test func sixEntriesHaveASliceEach() {
        let slices = ReportSlice.slices(entries(6))
        #expect(slices.map(\.name) == ["0", "1", "2", "3", "4", "5"])
        #expect(!slices.contains { $0.id == .smaller })
    }

    @Test(arguments: [7, 12])
    func moreEntriesShareTheSixthSlice(count: Int) {
        let entries = entries(count)
        let slices = ReportSlice.slices(entries)
        #expect(slices.count == 6)
        #expect(slices.dropLast().map(\.name) == ["0", "1", "2", "3", "4"])
        #expect(slices.last?.id == .smaller)
        #expect(slices.last?.total == entries.dropFirst(5).reduce(.zero) { $0 + $1.total })
        #expect(slices.reduce(0) { $0 + $1.percent } == 100)
    }

    @Test func percentTextNeverSaysZero() {
        #expect(ReportPercent.text(0).hasPrefix("<"))
        #expect(!ReportPercent.text(1).hasPrefix("<"))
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

@MainActor
struct ReportDayChartTests {
    /// Swift Charts stops the app when the values do not fit the scale, and only when it draws.
    @Test func draws() {
        let days = (1...31).map { day in
            LedgerTransaction(
                amount: Money(minorUnits: Int64(day)), kind: .expense, walletId: Sample.cash.id,
                categoryId: .init(rawValue: "a"), date: Sample.date(2026, 12, day), createdBy: Sample.user
            )
        }
        let report = MonthlyReport(
            transactions: days, categories: [], month: MonthKey(date: Sample.date(2026, 12, 1), calendar: Sample.calendar),
            calendar: Sample.calendar
        )
        let chart = ReportDayChart(
            days: report.days(of: .expense), firstDay: Sample.date(2026, 12, 1), calendar: Sample.calendar
        )
        #expect(ImageRenderer(content: chart.frame(width: 350)).cgImage != nil)
    }
}
