import Foundation
import LedgerCore
import Synchronization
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
    last: String? = nil, isArchived: Bool = false, updatedAt: Date = Sample.date(2026, 12, 1)
) -> RecurringRule {
    RecurringRule(
        id: .init(rawValue: id), amount: 100, kind: .expense, walletId: Sample.cash.id, categoryId: .init(rawValue: "food"),
        frequency: frequency, startDay: day(start), endDay: end.map(day), lastOccurrence: last.map(day), isArchived: isArchived,
        createdBy: Sample.user, createdAt: Sample.date(2026, 12, 1), updatedAt: updatedAt
    )
}

private struct ManualRuleRepository: RecurringRuleRepository {
    let stream = ManualStream<[RecurringRule]>()

    func rules() -> AsyncThrowingStream<[RecurringRule], any Error> { stream.make() }
    func add(_ rule: RecurringRule) throws { throw TestError() }
    func update(_ rule: RecurringRule, replacing old: RecurringRule) throws { throw TestError() }
    func stop(_ id: RecurringRule.ID, at date: Date) throws { throw TestError() }
    func record(_ day: DayKey, of rule: RecurringRule, createdBy user: UserID, at date: Date) throws { throw TestError() }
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

    @Test func theFormFindsTheStoredVersion() async {
        let model = await loadedModel([rule("a"), rule("b", .weekly)])
        #expect(model.latestVersion(of: .init(rawValue: "b"))?.frequency == .weekly)
        #expect(model.latestVersion(of: .init(rawValue: "c")) == nil)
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
            mode: .create, wallets: wallets, categories: categories,
            repository: repository ?? InMemoryRecurringRuleRepository(store: store),
            userID: Sample.user, latestVersion: { _ in nil }, calendar: Sample.calendar, now: now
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
        #expect(model.earliestDay == day("2026-12-31"))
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

    /// Otherwise the rule could be due only once, without the user having chosen that.
    @Test func aSuggestedEndFollowsTheFrequencyAndTheStart() {
        let model = makeModel()
        model.hasEnd = true
        model.frequency = .yearly
        #expect(model.endDay == day("2027-12-31"))
        model.frequency = .monthly
        #expect(model.endDay == day("2027-01-31"))
        // Within the first period, then past the suggested day.
        model.startDay = day("2027-01-15")
        #expect(model.endDay == day("2027-02-15"))
        model.startDay = day("2027-05-31")
        #expect(model.endDay == day("2027-06-30"))
        model.startDay = day("2026-12-31")
        #expect(model.endDay == day("2027-01-31"))
    }

    @Test func aChosenEndStays() {
        let model = makeModel()
        model.hasEnd = true
        model.endDay = day("2027-03-10")
        model.frequency = .yearly
        model.startDay = day("2027-01-15")
        #expect(model.endDay == day("2027-03-10"))
        // Off and on again asks for a new suggestion.
        model.hasEnd = false
        model.hasEnd = true
        #expect(model.endDay == day("2028-01-15"))
        model.frequency = .weekly
        #expect(model.endDay == day("2027-01-22"))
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

/// Notes what was written, to see that nothing else is.
private final class RecordingRuleRepository: RecurringRuleRepository {
    struct Update: Equatable {
        let new: RecurringRule
        let old: RecurringRule
    }

    private let state = Mutex<(updates: [Update], stops: [RecurringRule.ID])>(([], []))

    var updates: [Update] { state.withLock { $0.updates } }
    var stops: [RecurringRule.ID] { state.withLock { $0.stops } }

    func rules() -> AsyncThrowingStream<[RecurringRule], any Error> { AsyncThrowingStream { nil } }
    func add(_ rule: RecurringRule) throws { throw TestError() }
    func update(_ rule: RecurringRule, replacing old: RecurringRule) throws {
        state.withLock { $0.updates.append(Update(new: rule, old: old)) }
    }
    func stop(_ id: RecurringRule.ID, at date: Date) throws { state.withLock { $0.stops.append(id) } }
    func record(_ day: DayKey, of rule: RecurringRule, createdBy user: UserID, at date: Date) throws { throw TestError() }
}

/// The form for a rule that is stored already, opened on 31 December 2026.
@MainActor
struct RecurringEditingTests {
    private let repository = RecordingRuleRepository()
    private let now = Sample.date(2026, 12, 31)
    /// Not due yet, so everything can be changed.
    private let upcoming = rule("rent", from: "2027-01-31", to: "2027-06-30")
    private let running = rule("rent", from: "2026-11-30", to: "2027-06-30", last: "2026-12-30")

    /// - Parameter stored: What the list has when the form saves, if not `opened`.
    private func makeModel(
        _ opened: RecurringRule, stored: RecurringRule? = nil, repository: (any RecurringRuleRepository)? = nil
    ) -> RecurringEditorModel {
        let latest = stored ?? opened
        return RecurringEditorModel(
            mode: .edit(opened), wallets: [hiddenWallet, Sample.cash, Sample.bank], categories: categories,
            repository: repository ?? self.repository, userID: UserID(rawValue: "someone else"),
            latestVersion: { $0 == latest.id ? latest : nil }, calendar: Sample.calendar, now: now
        )
    }

    private func changed(_ rule: RecurringRule, _ change: (inout RecurringRule) -> Void) -> RecurringRule {
        var rule = rule
        change(&rule)
        return rule
    }

    @Test func opensWithWhatIsStored() {
        let model = makeModel(running)
        #expect(!model.isNew)
        #expect(model.amount == 100)
        #expect(model.walletId == Sample.cash.id)
        #expect(model.categoryId?.rawValue == "food")
        #expect(model.frequency == .monthly)
        #expect(model.startDay == day("2026-11-30"))
        #expect(model.endDay == day("2027-06-30"))
        #expect(model.canSave)
    }

    @Test func savesEveryChangeAndKeepsTheRest() throws {
        let model = makeModel(upcoming)
        model.amountText = "250"
        model.kind = .income
        model.categoryId = .init(rawValue: "salary")
        model.walletId = Sample.bank.id
        model.note = " New \n"
        model.frequency = .weekly
        model.startDay = day("2027-01-05")
        model.hasEnd = false
        #expect(model.save(now: now) == .saved)
        let update = try #require(repository.updates.first)
        #expect(update.old == upcoming)
        // Who created it and when stays, also when someone else changes it.
        #expect(update.new == changed(upcoming) {
            $0.amount = 250
            $0.kind = .income
            $0.categoryId = .init(rawValue: "salary")
            $0.walletId = Sample.bank.id
            $0.note = "New"
            $0.frequency = .weekly
            $0.startDay = day("2027-01-05")
            $0.endDay = nil
            $0.updatedAt = now
        })
    }

    @Test func savingWithoutAChangeWritesNothing() {
        #expect(makeModel(running).save(now: now) == .saved)
        #expect(repository.updates.isEmpty)
    }

    @Test func savingTwiceWritesOnce() {
        let model = makeModel(running)
        model.amountText = "250"
        #expect(model.save(now: now) == .saved)
        #expect(model.save(now: now) == .saved)
        // The form is closing: the button to stop must not act either.
        #expect(model.stop(now: now))
        #expect(repository.updates.count == 1)
        #expect(repository.stops.isEmpty)
    }

    @Test func aHiddenWalletAndCategoryOfTheRuleCanStay() {
        let model = makeModel(changed(running) {
            $0.walletId = hiddenWallet.id
            $0.categoryId = .init(rawValue: "secret")
        })
        #expect(model.availableWallets.map(\.name) == ["Old", "Cash", "Bank"])
        #expect(model.availableCategories.map(\.name) == ["food", "lunch", "secret"])
        model.amountText = "250"
        #expect(model.save(now: now) == .saved)
        #expect(repository.updates.first?.new.walletId == hiddenWallet.id)
    }

    // MARK: Days

    @Test func theScheduleIsLockedFromTheFirstDateOn() {
        #expect(!makeModel(upcoming).isScheduleLocked)
        #expect(!makeModel(rule("today", from: "2026-12-31")).isScheduleLocked)
        #expect(makeModel(rule("recorded", from: "2026-12-31", last: "2026-12-31")).isScheduleLocked)
        #expect(makeModel(rule("passed", from: "2026-12-30")).isScheduleLocked)
    }

    /// It started months ago, so its second occurrence lies in the past.
    @Test func turningTheEndOnSuggestsTheOccurrenceAfterToday() {
        let model = makeModel(rule("rent", from: "2026-01-31", last: "2026-12-31"))
        model.hasEnd = true
        #expect(model.endDay == day("2027-01-31"))
        #expect(model.earliestEnd == day("2026-12-31"))
        #expect(makeModel(upcoming).earliestEnd == day("2027-01-31"))
    }

    /// The form cannot know whether the stored day was chosen, so it leaves it alone.
    @Test func theStoredEndCountsAsChosen() {
        let model = makeModel(upcoming)
        model.frequency = .yearly
        #expect(model.endDay == day("2027-06-30"))
        model.startDay = day("2027-07-15")
        #expect(model.endDay == day("2027-07-15"))
    }

    @Test func aLastDayThatHasPassedIsNotSaved() {
        let model = makeModel(running)
        model.endDay = day("2026-12-31")
        #expect(model.save(now: Sample.date(2027, 1, 1, hour: 0)) == .endPassed)
        #expect(repository.updates.isEmpty)
        model.endDay = day("2027-01-01")
        #expect(model.save(now: Sample.date(2027, 1, 1, hour: 0)) == .saved)
    }

    @Test func aStartThatHasPassedIsNotSaved() {
        let model = makeModel(upcoming)
        model.startDay = day("2026-12-31")
        #expect(model.save(now: Sample.date(2027, 1, 1, hour: 0)) == .startPassed)
        #expect(repository.updates.isEmpty)
    }

    /// Due on the day the form opened: after midnight its days are locked, but not the rest.
    @Test func theFirstDatePassingLocksTheScheduleOnly() {
        let dueToday = rule("rent", from: "2026-12-31")
        let tomorrow = Sample.date(2027, 1, 1, hour: 0)
        let days = makeModel(dueToday)
        days.startDay = day("2027-01-05")
        #expect(days.save(now: tomorrow) == .outdated)
        #expect(repository.updates.isEmpty)

        let amount = makeModel(dueToday)
        amount.amountText = "250"
        #expect(amount.save(now: tomorrow) == .saved)
    }

    // MARK: Changed elsewhere while the form was open

    /// An old copy of the other fields must not go back over them.
    @Test func anotherDevicesChangeStays() {
        let stored = changed(upcoming) {
            $0.note = "Flat"
            $0.startDay = day("2027-02-28")
            $0.updatedAt = Sample.date(2026, 12, 30)
        }
        let model = makeModel(upcoming, stored: stored)
        model.amountText = "250"
        #expect(model.save(now: now) == .saved)
        #expect(repository.updates == [.init(new: changed(stored) { $0.amount = 250; $0.updatedAt = now }, old: stored)])
    }

    /// A category belongs to one kind, so the two are never mixed from two devices.
    @Test func aCategoryIsSavedWithItsKind() {
        let stored = changed(upcoming) { $0.kind = .income; $0.categoryId = .init(rawValue: "salary") }
        let model = makeModel(upcoming, stored: stored)
        model.categoryId = .init(rawValue: "lunch")
        #expect(model.save(now: now) == .saved)
        #expect(repository.updates.first?.new.kind == .expense)
        #expect(repository.updates.first?.new.categoryId.rawValue == "lunch")
    }

    /// Another app stored a kind that does not fit the category. Only the kind is corrected.
    @Test func theKindAloneCanBeChanged() {
        let model = makeModel(changed(running) { $0.kind = .income })
        #expect(!model.canSave)
        model.kind = .expense
        #expect(model.save(now: now) == .saved)
        #expect(repository.updates.first?.new.kind == .expense)
    }

    @Test func aRuleThatIsOverIsNotChanged() {
        for stored in [changed(running) { $0.isArchived = true }, changed(running) { $0.endDay = day("2026-12-30") }] {
            let model = makeModel(running, stored: stored)
            model.amountText = "250"
            #expect(model.save(now: now) == .over)
            // Not even without a change: the form should say why the rule is gone from the list.
            #expect(makeModel(running, stored: stored).save(now: now) == .over)
        }
        #expect(repository.updates.isEmpty)
    }

    @Test func otherDaysAreNotSavedOnceOneWasRecorded() {
        let model = makeModel(upcoming, stored: changed(upcoming) { $0 = rule("rent", from: "2027-01-31", last: "2027-01-31") })
        model.frequency = .weekly
        #expect(model.save(now: now) == .outdated)
        #expect(repository.updates.isEmpty)
    }

    /// Each device chose a day that was fine by itself. The rules would reject both together.
    @Test func anEndBeforeAnotherDevicesStartIsNotSaved() {
        let model = makeModel(upcoming, stored: changed(upcoming) { $0.startDay = day("2027-05-31") })
        model.endDay = day("2027-03-31")
        #expect(model.save(now: now) == .outdated)
        #expect(repository.updates.isEmpty)
    }

    // MARK: Stopping

    @Test func stoppingDoesNotSaveTheForm() {
        let model = makeModel(running)
        model.amountText = ""
        #expect(model.stop(now: now))
        #expect(model.stop(now: now))
        #expect(repository.stops == [running.id])
        #expect(repository.updates.isEmpty)
    }

    @Test func stoppingWhatIsStoppedAlreadyWritesNothing() {
        #expect(makeModel(running, stored: changed(running) { $0.isArchived = true }).stop(now: now))
        #expect(repository.stops.isEmpty)
    }

    @Test func aRejectedWriteIsReportedAndCanBeTriedAgain() {
        let model = makeModel(running, repository: ManualRuleRepository())
        model.amountText = "250"
        #expect(model.save(now: now) == .failed)
        #expect(!model.stop(now: now))
        #expect(model.save(now: now) == .failed)
    }
}
