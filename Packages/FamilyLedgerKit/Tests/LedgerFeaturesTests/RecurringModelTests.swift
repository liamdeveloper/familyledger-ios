import Foundation
import LedgerCore
import Testing
@testable import LedgerFeatures

private func category(
    _ id: String, kind: TransactionKind = .expense, isArchived: Bool = false, parent: String? = nil
) -> LedgerCore.Category {
    LedgerCore.Category(
        id: .init(rawValue: id), name: id, kind: kind, icon: "bag", colorHex: "#FF2D55",
        isArchived: isArchived, parentId: parent.map(LedgerCore.Category.ID.init(rawValue:))
    )
}

private func day(_ rawValue: String) -> DayKey {
    guard let day = DayKey(rawValue: rawValue) else { preconditionFailure(rawValue) }
    return day
}

private func rule(
    _ id: String, _ frequency: RecurrenceFrequency = .monthly, from start: String = "2026-12-29", to end: String? = nil,
    isArchived: Bool = false, updatedAt: Date = Sample.date(2026, 12, 1)
) -> RecurringRule {
    RecurringRule(
        id: .init(rawValue: id), amount: 100, kind: .expense, walletId: Sample.cash.id, categoryId: .init(rawValue: "food"),
        frequency: frequency, startDay: day(start), endDay: end.map(day), isArchived: isArchived,
        createdBy: Sample.user, createdAt: Sample.date(2026, 12, 1), updatedAt: updatedAt
    )
}

private struct ManualRuleRepository: RecurringRuleRepository {
    let stream = ManualStream<[RecurringRule]>()

    func rules() -> AsyncThrowingStream<[RecurringRule], any Error> { stream.make() }
    func add(_ rule: RecurringRule) throws { throw TestError() }
}

private struct ManualWalletRepository: WalletRepository {
    let stream = ManualStream<[Wallet]>()

    func wallets() -> AsyncThrowingStream<[Wallet], any Error> { stream.make() }
    func add(_ wallet: Wallet) throws { throw TestError() }
    func update(_ wallet: Wallet) throws { throw TestError() }
}

private let hiddenWallet = Wallet(
    id: .init(rawValue: "old"), name: "Old", icon: "card", initialBalance: 0, isArchived: true, createdAt: Sample.date(2025, 1, 1)
)
private let categories = [
    category("food"), category("lunch", parent: "food"), category("salary", kind: .income), category("secret", isArchived: true),
]

@MainActor
struct RecurringListModelTests {
    private func makeModel(_ repositories: LedgerRepositories, now: Date = Sample.date(2026, 12, 29)) -> RecurringListModel {
        RecurringListModel(repositories: repositories, userID: Sample.user, calendar: Sample.calendar, now: now)
    }

    private func loadedModel(_ rules: [RecurringRule]) async -> RecurringListModel {
        let store = InMemoryLedgerStore(wallets: [Sample.cash, hiddenWallet], categories: categories, rules: rules)
        let model = makeModel(.inMemory(store: store))
        await observing(model.observeRules) {
            await observing(model.observeWallets) {
                await observing(model.observeCategories) {
                    await waitUntil { model.hasLoaded }
                }
            }
        }
        return model
    }

    private func active(_ model: RecurringListModel) -> [String] { model.activeRules.map(\.id.rawValue) }
    private func ended(_ model: RecurringListModel) -> [String] { model.endedRules.map(\.id.rawValue) }

    @Test func activeRulesAreSortedByTheirNextOccurrence() async {
        let model = await loadedModel([
            rule("future", from: "2027-03-01"), rule("today", .weekly, from: "2026-12-22"),
            rule("yearly", .yearly, from: "2026-12-28"), rule("over", from: "2026-11-30", to: "2026-12-29"),
            rule("tomorrow", .daily, from: "2026-12-30"),
        ])
        #expect(active(model) == ["today", "tomorrow", "future", "yearly", "over"])
        #expect(ended(model).isEmpty)
    }

    @Test func stoppedAndEndedRulesAreListedApartNewestChangeFirst() async {
        let model = await loadedModel([
            rule("ended", to: "2026-12-28", updatedAt: Sample.date(2026, 12, 2)),
            rule("stopped", isArchived: true, updatedAt: Sample.date(2026, 12, 3)),
            rule("lastDayIsToday", .daily, to: "2026-12-29"),
        ])
        #expect(active(model) == ["lastDayIsToday"])
        #expect(ended(model) == ["stopped", "ended"])
    }

    @Test func theScheduleSaysWhenItIsDueNextOrWhyNot() async {
        let model = await loadedModel([])
        func text(_ rule: RecurringRule) -> String { model.schedule(of: rule) }
        let end = day("2027-01-31").noon(in: Sample.calendar).formatted(.dateTime.day().month().year())
        let past = day("2026-12-28").noon(in: Sample.calendar).formatted(.dateTime.day().month().year())

        #expect(text(rule("a", .daily)) == "Every day · Next: Today")
        #expect(text(rule("a", from: "2027-01-31")) == "Every month · Next: \(end)")
        #expect(text(rule("a", .weekly, from: "2026-12-28", to: "2027-01-03")) == "Every week · No more dates")
        #expect(text(rule("a", .yearly, from: "2026-12-01", to: "2026-12-28")) == "Every year · Ended \(past)")
        // Stopped counts first, although its last day has passed too.
        #expect(text(rule("a", from: "2026-12-01", to: "2026-12-28", isArchived: true)) == "Every month · Stopped")
    }

    @Test func aNewDayMovesTheNextOccurrenceAndEndsRules() async {
        let model = await loadedModel([rule("monthly"), rule("week", .weekly, from: "2026-12-30"), rule("last", .daily, to: "2026-12-29")])
        #expect(active(model) == ["last", "monthly", "week"])
        // The last second of the day, then the first one of the next.
        model.followToday(now: Sample.date(2026, 12, 30, hour: 0).addingTimeInterval(-1))
        #expect(model.today == day("2026-12-29"))
        model.followToday(now: Sample.date(2026, 12, 30, hour: 0))
        #expect(model.today == day("2026-12-30"))
        #expect(active(model) == ["week", "monthly"])
        #expect(ended(model) == ["last"])
    }

    /// Hiding only takes them out of the pickers.
    @Test func hiddenWalletsAndCategoriesAreStillFound() async {
        let model = await loadedModel([])
        #expect(model.wallet(id: hiddenWallet.id)?.name == "Old")
        #expect(model.category(id: .init(rawValue: "secret"))?.name == "secret")
        #expect(model.category(id: .init(rawValue: "nowhere")) == nil)
    }

    @Test func signShowsTheDirection() {
        var income = rule("a")
        income.kind = .income
        #expect(income.signedText == "+" + Money(minorUnits: 100).formatted())
        #expect(rule("a").signedText == Money(minorUnits: -100).formatted())
    }

    // MARK: What arrives first

    /// 0 = rules, 1 = wallets, 2 = categories: whichever is last or fails, nothing shows until all are here.
    @Test(arguments: 0..<3)
    func waitsForAllStreamsAndRecoversFromAFailure(source: Int) async {
        let rules = ManualRuleRepository()
        let wallets = ManualWalletRepository()
        let manualCategories = ManualCategoryRepository()
        let fakes = LedgerRepositories.inMemory()
        let model = makeModel(LedgerRepositories(
            wallets: wallets, categories: manualCategories, transactions: fakes.transactions, budgets: fakes.budgets,
            recurringRules: rules
        ))
        let sends = [
            { rules.stream.send([rule("a")]) }, { wallets.stream.send([Sample.cash]) }, { manualCategories.stream.send(categories) },
        ]
        let fails = [rules.stream.fail, wallets.stream.fail, manualCategories.stream.fail]
        func start() -> [Task<Void, Never>] {
            [Task { await model.observeRules() }, Task { await model.observeWallets() }, Task { await model.observeCategories() }]
        }
        func isObserved() -> Bool { rules.stream.isObserved && wallets.stream.isObserved && manualCategories.stream.isObserved }

        let first = start()
        await waitUntil(isObserved)
        for index in 0..<3 where index != source { sends[index]() }
        // Long enough for both to arrive.
        try? await Task.sleep(for: .milliseconds(50))
        #expect(!model.hasLoaded)
        sends[source]()
        await waitUntil { model.hasLoaded }

        // Also after everything was on screen: it would never change again.
        fails[source]()
        await waitUntil { model.loadFailed }
        #expect(!model.hasLoaded)
        first.forEach { $0.cancel() }

        model.reload()
        #expect(model.attempt == 1)
        let second = start()
        await waitUntil { !model.loadFailed }
        for send in sends { send() }
        await waitUntil { model.hasLoaded }
        second.forEach { $0.cancel() }
    }
}

@MainActor
struct RecurringEditorModelTests {
    let store = InMemoryLedgerStore(wallets: [hiddenWallet, Sample.cash, Sample.bank], categories: categories)

    private func makeModel(
        wallets: [Wallet] = [hiddenWallet, Sample.cash, Sample.bank], repository: (any RecurringRuleRepository)? = nil,
        now: Date = Sample.date(2026, 12, 31)
    ) -> RecurringEditorModel {
        RecurringEditorModel(
            wallets: wallets, categories: categories,
            repository: repository ?? InMemoryRecurringRuleRepository(store: store),
            userID: Sample.user, calendar: Sample.calendar, now: now
        )
    }

    private func fill(_ model: RecurringEditorModel) {
        model.amountText = "5.000.000"
        model.categoryId = .init(rawValue: "food")
    }

    private func stored() async throws -> [RecurringRule] {
        var iterator = InMemoryRecurringRuleRepository(store: store).rules().makeAsyncIterator()
        return try #require(try await iterator.next())
    }

    @Test func startsTodayEveryMonthWithoutAnEnd() {
        let model = makeModel()
        #expect(model.startDay == day("2026-12-31"))
        #expect(model.earliestStart == day("2026-12-31"))
        #expect(model.frequency == .monthly)
        #expect(!model.hasEnd)
        // The first wallet that is not hidden.
        #expect(model.walletId == Sample.cash.id)
        #expect(!model.canSave)
    }

    @Test func savesWhatWasEntered() async throws {
        let model = makeModel()
        fill(model)
        model.kind = .income
        #expect(model.categoryId == nil, "Food is an expense")
        #expect(!model.canSave)
        model.categoryId = .init(rawValue: "salary")
        model.walletId = Sample.bank.id
        model.note = "  Work \n"
        model.frequency = .weekly
        model.startDay = day("2027-01-04")
        model.endDay = day("2027-06-30")
        #expect(model.save(now: Sample.date(2026, 12, 31, hour: 13)) == .saved)

        let rules = try await stored()
        let rule = try #require(rules.first)
        #expect(rules.count == 1)
        #expect(rule.amount == 5_000_000)
        #expect(rule.kind == .income)
        #expect(rule.categoryId.rawValue == "salary")
        #expect(rule.walletId == Sample.bank.id)
        #expect(rule.note == "Work")
        #expect(rule.frequency == .weekly)
        #expect(rule.startDay == day("2027-01-04"))
        #expect(rule.endDay == day("2027-06-30"))
        #expect(rule.lastOccurrence == nil)
        #expect(!rule.isArchived)
        #expect(rule.createdBy == Sample.user)
    }

    @Test func savingTwiceAddsOneRule() async throws {
        let model = makeModel()
        fill(model)
        let now = Sample.date(2026, 12, 31)
        #expect(model.save(now: now) == .saved)
        #expect(model.save(now: now) == .saved)
        #expect(try await stored().count == 1)
    }

    /// The form was open at midnight. The day is not changed silently: the user decides.
    @Test func aStartThatHasPassedMeanwhileIsNotSaved() async throws {
        let model = makeModel()
        fill(model)
        let newDay = Sample.date(2027, 1, 1, hour: 0)
        #expect(model.save(now: newDay) == .startPassed)
        #expect(model.startDay == day("2026-12-31"))
        #expect(try await stored().isEmpty)

        model.startDay = day("2027-01-01")
        #expect(model.save(now: newDay) == .saved)
        #expect(try await stored().count == 1)
    }

    @Test func turningTheEndOnSuggestsTheSecondOccurrence() {
        let model = makeModel()
        model.hasEnd = true
        #expect(model.endDay == day("2027-01-31"))
        model.hasEnd = false
        #expect(model.endDay == nil)
        model.frequency = .daily
        model.hasEnd = true
        #expect(model.endDay == day("2027-01-01"))
    }

    @Test func theEndIsNeverBeforeTheStart() {
        let model = makeModel()
        model.endDay = day("2027-02-10")
        model.startDay = day("2027-02-10")
        #expect(model.endDay == day("2027-02-10"))
        model.startDay = day("2027-03-01")
        #expect(model.endDay == day("2027-03-01"))
    }

    @Test(arguments: [
        (RecurrenceFrequency.monthly, "2027-01-28", false), (.monthly, "2027-01-29", true), (.monthly, "2026-12-31", true),
        (.yearly, "2028-02-29", true), (.yearly, "2028-02-28", false), (.yearly, "2026-12-31", false),
        (.weekly, "2026-12-31", false), (.daily, "2026-12-31", false),
    ])
    func explainsShorterMonthsOnlyWhereTheyMatter(frequency: RecurrenceFrequency, start: String, expected: Bool) {
        let model = makeModel()
        model.frequency = frequency
        model.startDay = day(start)
        #expect(model.usesLastDayOfShorterMonths == expected)
    }

    @Test(arguments: ["", "0", "-5", "1.5a", "1000000000000000"])
    func needsAValidAmount(text: String) {
        let model = makeModel()
        fill(model)
        #expect(model.canSave)
        model.amountText = text
        #expect(!model.canSave)
        #expect(model.save(now: Sample.date(2026, 12, 31)) == .invalid)
    }

    @Test func hiddenWalletsAndCategoriesCannotBeChosen() {
        let model = makeModel()
        #expect(model.availableWallets.map(\.name) == ["Cash", "Bank"])
        #expect(model.availableCategories.map(\.name) == ["food", "lunch"])
        #expect(makeModel(wallets: [hiddenWallet]).walletId == nil)
    }

    @Test func aRejectedWriteIsReportedAndCanBeTriedAgain() {
        let model = makeModel(repository: ManualRuleRepository())
        fill(model)
        #expect(model.save(now: Sample.date(2026, 12, 31)) == .failed)
        #expect(model.save(now: Sample.date(2026, 12, 31)) == .failed)
    }
}
