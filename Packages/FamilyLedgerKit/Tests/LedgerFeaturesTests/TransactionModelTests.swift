import Foundation
import LedgerCore
import Testing
@testable import LedgerFeatures

private let food = LedgerCore.Category(id: .init(rawValue: "food"), name: "Food", kind: .expense, icon: "food", colorHex: "#FF9500")
private let oldHobby = LedgerCore.Category(id: .init(rawValue: "hobby"), name: "Hobby", kind: .expense, icon: "movie", colorHex: "#5856D6", isArchived: true)
private let salary = LedgerCore.Category(id: .init(rawValue: "salary"), name: "Salary", kind: .income, icon: "cash", colorHex: "#34C759")

private func transaction(
    _ id: String,
    _ amount: Money,
    kind: TransactionKind = .expense,
    wallet: Wallet = Sample.cash,
    date: Date
) -> LedgerTransaction {
    LedgerTransaction(
        id: .init(rawValue: id), amount: amount, kind: kind, walletId: wallet.id,
        categoryId: kind == .income ? salary.id : food.id, date: date,
        createdBy: Sample.user, createdAt: date, updatedAt: date
    )
}

/// Current wallets as stored, read from a fresh stream.
private func storedWallets(_ repositories: LedgerRepositories) async -> [Wallet.ID: Wallet] {
    var iterator = repositories.wallets.wallets().makeAsyncIterator()
    let wallets = (try? await iterator.next()) ?? []
    return Dictionary(uniqueKeysWithValues: wallets.map { ($0.id, $0) })
}

struct TransactionGroupingTests {
    @Test func groupsByDayNewestFirstWithDailyNet() {
        let transactions = [
            transaction("c", 30_000, date: Sample.date(2026, 12, 17, hour: 20)),
            transaction("b", 500_000, kind: .income, date: Sample.date(2026, 12, 17, hour: 8)),
            transaction("a", 45_000, date: Sample.date(2026, 12, 15)),
        ]

        let groups = TransactionDayGroup.groups(transactions, calendar: Sample.calendar)

        #expect(groups.map { $0.transactions.map(\.id.rawValue) } == [["c", "b"], ["a"]])
        #expect(groups.map(\.day) == [Sample.calendar.startOfDay(for: Sample.date(2026, 12, 17)), Sample.calendar.startOfDay(for: Sample.date(2026, 12, 15))])
        #expect(groups.map(\.net) == [470_000, -45_000])
    }

    @Test func dayBoundaryFollowsTheCalendarTimeZone() {
        // 23:30 and 00:30 local time are different days even though they are an hour apart.
        let lateNight = transaction("late", 1, date: Sample.date(2026, 12, 16, hour: 23).addingTimeInterval(1_800))
        let earlyMorning = transaction("early", 1, date: Sample.date(2026, 12, 17, hour: 0).addingTimeInterval(1_800))

        let groups = TransactionDayGroup.groups([earlyMorning, lateNight], calendar: Sample.calendar)

        #expect(groups.count == 2)
    }

    @Test func monthSummary() {
        let summary = MonthSummary([
            transaction("a", 45_000, date: .now),
            transaction("b", 20_000_000, kind: .income, date: .now),
            transaction("c", 5_000, date: .now),
        ])

        #expect(summary == MonthSummary(income: 20_000_000, expense: 50_000))
        #expect(summary.net == 19_950_000)
    }

    /// Bar thresholds: green below 80%, orange from 80%, red from 100%. The percent is rounded
    /// down, so 99.99% spent is still orange.
    @Test(arguments: [
        (Money(minorUnits: 0), Int64(0), SpendingProgress.Level.normal),
        (3_500_000, 35, .normal),
        (7_999_999, 79, .normal),
        (8_000_000, 80, .warning),
        (9_999_999, 99, .warning),
        (10_000_000, 100, .exceeded),
        (10_800_000, 108, .exceeded),
    ])
    func spendingProgress(expense: Money, percent: Int64, level: SpendingProgress.Level) {
        let progress = SpendingProgress(MonthSummary(income: 10_000_000, expense: expense))
        #expect(progress?.percent == percent)
        #expect(progress?.level == level)
    }

    @Test func spendingProgressNeedsIncomeAndNeverOverflows() {
        #expect(SpendingProgress(MonthSummary(income: .zero, expense: 50_000)) == nil)
        let huge = Money(minorUnits: .max)
        #expect(SpendingProgress(MonthSummary(income: huge, expense: huge))?.level == .exceeded)
        #expect(SpendingProgress(MonthSummary(income: 1, expense: huge))?.level == .exceeded)
    }

    @Test func signedTextShowsDirection() {
        #expect(TransactionListView.signedText(for: transaction("a", 45_000, date: .now)).hasPrefix("-"))
        #expect(TransactionListView.signedText(for: transaction("b", 45_000, kind: .income, date: .now)).hasPrefix("+"))
    }
}

@MainActor
struct TransactionListModelTests {
    let store = InMemoryLedgerStore(wallets: [Sample.cash, Sample.bank], categories: [food, salary], calendar: Sample.calendar)
    var repositories: LedgerRepositories { .inMemory(store: store) }

    private func makeModel() -> TransactionListModel {
        TransactionListModel(repositories: repositories, userID: Sample.user, calendar: Sample.calendar, now: Sample.date(2026, 12, 17))
    }

    @Test func showsOnlyTheSelectedMonthAndFollowsMonthChanges() async throws {
        try repositories.transactions.add(transaction("dec", 10_000, date: Sample.date(2026, 12, 3)))
        try repositories.transactions.add(transaction("nov", 20_000, date: Sample.date(2026, 11, 28)))
        let model = makeModel()
        #expect(model.month == MonthKey(year: 2026, month: 12))

        await observing(model.observeTransactions) {
            await waitUntil { model.hasLoaded }
        }
        #expect(model.transactions.map(\.id.rawValue) == ["dec"])

        model.showPreviousMonth()
        #expect(!model.hasLoaded)
        await observing(model.observeTransactions) {
            await waitUntil { model.hasLoaded }
        }
        #expect(model.month == MonthKey(year: 2026, month: 11))
        #expect(model.transactions.map(\.id.rawValue) == ["nov"])

        model.showNextMonth()
        model.showNextMonth()
        #expect(model.month == MonthKey(year: 2027, month: 1))
    }

    @Test func editorOpensOnlyAfterWalletsAndCategoriesLoaded() async {
        let model = makeModel()
        #expect(!model.canOpenEditor)

        await observing(model.observeWallets) {
            await waitUntil { !model.wallets.isEmpty }
        }
        #expect(!model.canOpenEditor)

        await observing(model.observeCategories) {
            await waitUntil { model.canOpenEditor }
        }
        #expect(!model.categories.isEmpty)
    }

    @Test func deleteRestoresTheWalletBalance() async throws {
        try repositories.transactions.add(transaction("t", 30_000, date: Sample.date(2026, 12, 10)))
        #expect(await storedWallets(repositories)[Sample.cash.id]?.balance == 70_000)
        let model = makeModel()

        await observing(model.observeTransactions) {
            await waitUntil { model.hasLoaded }
            model.delete(model.transactions[0])
            await waitUntil { model.transactions.isEmpty }
        }

        #expect(await storedWallets(repositories)[Sample.cash.id]?.balance == 100_000)
        #expect(!model.writeFailed)
    }

    /// The double-delete drift found in T6: on Firestore a second delete adds the amount back
    /// again. The fake rejects the second delete instead, so a missing guard shows up here as
    /// `writeFailed`.
    @Test func deletingTwiceChangesTheBalanceOnce() async throws {
        try repositories.transactions.add(transaction("t", 30_000, date: Sample.date(2026, 12, 10)))
        let model = makeModel()

        await observing(model.observeTransactions) {
            await waitUntil { model.hasLoaded }
            let row = model.transactions[0]
            model.delete(row)
            model.delete(row)  // A second swipe on the same row before the list refreshes.
        }

        #expect(await storedWallets(repositories)[Sample.cash.id]?.balance == 100_000)
        #expect(!model.writeFailed)
    }

    /// Another device can delete the transaction while the user is still being asked.
    @Test func deletingWhatIsAlreadyGoneChangesNothing() async throws {
        try repositories.transactions.add(transaction("t", 30_000, date: Sample.date(2026, 12, 10)))
        let model = makeModel()

        try await observing(model.observeTransactions) {
            await waitUntil { model.hasLoaded }
            let asked = model.transactions[0]
            model.pendingDeletion = asked
            try repositories.transactions.delete(asked)
            await waitUntil { model.transactions.isEmpty }
            model.delete(asked)
        }

        #expect(await storedWallets(repositories)[Sample.cash.id]?.balance == 100_000)
        #expect(!model.writeFailed)
    }

    /// Otherwise the transaction would not be found in the new month, and nothing would be deleted.
    @Test func theMonthStaysWhileAskingAboutADeletion() {
        let model = makeModel()
        let december = model.month
        model.pendingDeletion = transaction("t", 30_000, date: Sample.date(2026, 12, 10))
        model.followCurrentMonth(now: Sample.date(2027, 1, 1))
        #expect(model.month == december)

        model.pendingDeletion = nil
        model.followCurrentMonth(now: Sample.date(2027, 1, 1))
        #expect(model.month == december.next)
    }

    @Test func detailsNameTheTransaction() async {
        let model = makeModel()
        var lunch = transaction("t", 30_000, date: Sample.date(2026, 12, 10))
        // The invisible character after the minus sign keeps a line from breaking there.
        let amount = "-\u{2060}" + TransactionListView.signedText(for: lunch).dropFirst()
        // Nothing is loaded yet: no empty lines or stray commas.
        #expect(model.details(of: lunch).split(separator: "\n").count == 2)
        #expect(model.details(of: lunch).hasPrefix(amount + "\n"))

        await observing(model.observeWallets) {
            await observing(model.observeCategories) {
                await waitUntil { model.canOpenEditor }
            }
        }
        lunch.note = "Phở"
        let lines = model.details(of: lunch).components(separatedBy: "\n")
        #expect(lines.count == 3)
        #expect(lines[0] == "Food, " + amount)
        #expect(lines[1] == "Phở")
        #expect(lines[2].hasSuffix(", " + Sample.cash.name))
    }

    @Test func failedDeleteKeepsTheRow() async throws {
        let model = TransactionListModel(
            repositories: LedgerRepositories(
                wallets: repositories.wallets,
                categories: repositories.categories,
                transactions: RejectingTransactionRepository(stored: [transaction("t", 1, date: Sample.date(2026, 12, 10))]),
                budgets: repositories.budgets
            ),
            userID: Sample.user, calendar: Sample.calendar, now: Sample.date(2026, 12, 17)
        )

        await observing(model.observeTransactions) {
            await waitUntil { model.hasLoaded }
            model.delete(model.transactions[0])
        }

        #expect(model.transactions.map(\.id.rawValue) == ["t"])
        #expect(model.writeFailed)
    }

    // MARK: Loading again after a failure

    @Test func failureOfOneMonthDoesNotStickToTheNext() async {
        let model = TransactionListModel(
            repositories: LedgerRepositories(
                wallets: repositories.wallets,
                categories: repositories.categories,
                transactions: RecoveringTransactionRepository(store: store),
                budgets: repositories.budgets
            ),
            userID: Sample.user, calendar: Sample.calendar, now: Sample.date(2026, 12, 17)
        )
        await model.observeTransactions()
        #expect(model.loadFailed)

        model.showNextMonth()
        await observing(model.observeTransactions) {
            await waitUntil { model.hasLoaded }
        }

        #expect(!model.loadFailed)
        #expect(model.transactions.isEmpty)
    }

    // MARK: Late results of the previous month

    /// Starts loading December, then moves on to January before December delivers anything.
    private func leaveDecemberWhileItLoads(
        _ repository: ManualTransactionRepository
    ) async -> (model: TransactionListModel, december: MonthKey, observation: Task<Void, Never>) {
        let model = TransactionListModel(
            repositories: LedgerRepositories(
                wallets: repositories.wallets, categories: repositories.categories, transactions: repository,
                budgets: repositories.budgets
            ),
            userID: Sample.user, calendar: Sample.calendar, now: Sample.date(2026, 12, 17)
        )
        let december = model.month
        let observation = Task { await model.observeTransactions() }
        await waitUntil { repository.isObserved(december) }
        model.showNextMonth()
        return (model, december, observation)
    }

    @Test func ignoresLateValuesOfThePreviousMonth() async {
        let repository = ManualTransactionRepository()
        let (model, december, observation) = await leaveDecemberWhileItLoads(repository)

        repository.send([transaction("dec", 10_000, date: Sample.date(2026, 12, 3))], in: december)
        repository.finish(december)
        await observation.value

        #expect(model.transactions.isEmpty)
        #expect(model.loadedMonth == nil)
    }

    @Test func ignoresALateFailureOfThePreviousMonth() async {
        let repository = ManualTransactionRepository()
        let (model, december, observation) = await leaveDecemberWhileItLoads(repository)

        repository.finish(december, throwing: TestError())
        await observation.value

        #expect(!model.loadFailed)
    }

    // MARK: Wallets and categories

    @Test func walletFailureBlocksOnlyTheFormUntilLoadedAgain() async {
        let model = TransactionListModel(
            repositories: LedgerRepositories(
                wallets: RecoveringWalletRepository(store: store),
                categories: RecoveringCategoryRepository(store: store),
                transactions: repositories.transactions,
                budgets: repositories.budgets
            ),
            userID: Sample.user, calendar: Sample.calendar, now: Sample.date(2026, 12, 17)
        )
        #expect(!model.editorDataFailed)

        await model.observeWallets()
        #expect(model.walletsFailed)
        #expect(!model.categoriesFailed)
        await model.observeCategories()
        #expect(model.categoriesFailed)
        #expect(model.editorDataFailed)
        #expect(!model.loadFailed)

        let attempt = model.editorDataAttempt
        model.reloadEditorData()
        #expect(model.editorDataAttempt != attempt)
        await observing(model.observeWallets) {
            await observing(model.observeCategories) {
                await waitUntil { model.canOpenEditor }
            }
        }
        #expect(!model.editorDataFailed)
        #expect(!model.walletsFailed)
        #expect(!model.categoriesFailed)
    }

    // MARK: Current month

    @Test func followsTheNewMonthOnlyFromTheCurrentOne() {
        let model = makeModel()
        model.followCurrentMonth(now: Sample.date(2026, 12, 31))
        #expect(model.month == MonthKey(year: 2026, month: 12))

        model.followCurrentMonth(now: Sample.date(2027, 1, 1))
        #expect(model.month == MonthKey(year: 2027, month: 1))

        // A month the user chose stays, also when the next month begins.
        model.showPreviousMonth()
        model.followCurrentMonth(now: Sample.date(2027, 1, 2))
        #expect(model.month == MonthKey(year: 2026, month: 12))
        model.followCurrentMonth(now: Sample.date(2027, 2, 1))
        #expect(model.month == MonthKey(year: 2026, month: 12))
    }

    @Test func showsTheMonthOfANewOrMovedTransaction() {
        let model = makeModel()
        let january = transaction("a", 1, date: Sample.date(2027, 1, 1))
        model.showMonth(of: january, replacing: nil)
        #expect(model.month == MonthKey(year: 2027, month: 1))

        var moved = january
        moved.date = Sample.date(2026, 11, 5)
        model.showMonth(of: moved, replacing: january)
        #expect(model.month == MonthKey(year: 2026, month: 11))
    }

    /// In another time zone the stored month can differ from the one `date` falls in now.
    @Test func editWithoutANewDateStaysInTheMonthOnScreen() {
        let model = makeModel()
        let old = transaction("a", 1, date: Sample.date(2026, 11, 30))
        var edited = old
        edited.note = "Lunch"

        model.showMonth(of: edited, replacing: old)

        #expect(model.month == MonthKey(year: 2026, month: 12))
    }
}

@MainActor
struct TransactionEditorModelTests {
    let store = InMemoryLedgerStore(
        wallets: [Sample.cash, Sample.bank],
        categories: [food, oldHobby, salary],
        calendar: Sample.calendar
    )
    var repositories: LedgerRepositories { .inMemory(store: store) }

    private func makeEditor(
        _ mode: TransactionEditorModel.Mode,
        wallets: [Wallet] = [Sample.cash, Sample.bank],
        latestVersion: @escaping @MainActor (LedgerTransaction.ID) -> LedgerTransaction? = { _ in nil },
        didSave: @escaping @MainActor (LedgerTransaction, LedgerTransaction?) -> Void = { _, _ in }
    ) -> TransactionEditorModel {
        TransactionEditorModel(
            mode: mode,
            wallets: wallets,
            categories: [food, oldHobby, salary],
            repository: repositories.transactions,
            userID: Sample.user,
            latestVersion: latestVersion,
            didSave: didSave,
            now: Sample.date(2026, 12, 17)
        )
    }

    @Test func newFormDefaultsToFirstActiveWalletAndNoCategory() {
        var archivedCash = Sample.cash
        archivedCash.isArchived = true
        let editor = makeEditor(.create, wallets: [archivedCash, Sample.bank])

        #expect(editor.kind == .expense)
        #expect(editor.walletId == Sample.bank.id)
        #expect(editor.categoryId == nil)
        #expect(editor.date == Sample.date(2026, 12, 17))
        #expect(editor.availableWallets.map(\.id) == [Sample.bank.id])
        #expect(!editor.canSave)
    }

    @Test func createSavesTransactionAndUpdatesBalance() async {
        let editor = makeEditor(.create)
        editor.amountText = "45.000"
        editor.categoryId = food.id
        editor.note = "  Phở  "
        #expect(editor.canSave)

        #expect(editor.save() == .saved)

        var iterator = repositories.transactions.transactions(in: MonthKey(year: 2026, month: 12)!).makeAsyncIterator()
        let saved = try? await iterator.next()?.first
        #expect(saved?.amount == 45_000)
        #expect(saved?.kind == .expense)
        #expect(saved?.categoryId == food.id)
        #expect(saved?.walletId == Sample.cash.id)
        #expect(saved?.note == "Phở")
        #expect(saved?.createdBy == Sample.user)
        #expect(await storedWallets(repositories)[Sample.cash.id]?.balance == 55_000)
    }

    @Test func savingTwiceAddsOneTransaction() async {
        var saved: [LedgerTransaction] = []
        let editor = makeEditor(.create, didSave: { new, old in
            #expect(old == nil)
            saved.append(new)
        })
        editor.amountText = "45000"
        editor.categoryId = food.id

        #expect(editor.save() == .saved)
        #expect(editor.save() == .saved)

        #expect(saved.count == 1)
        #expect(await storedWallets(repositories)[Sample.cash.id]?.balance == 55_000)
    }

    /// The second save may come before the list has the first one, so it would add the same
    /// balance change again.
    @Test func savingAnEditTwiceChangesTheBalanceOnce() async throws {
        let original = transaction("t", 30_000, date: Sample.date(2026, 12, 10))
        try repositories.transactions.add(original)
        let editor = makeEditor(.edit(original), latestVersion: { _ in original })
        editor.amountText = "50000"

        #expect(editor.save() == .saved)
        #expect(editor.save() == .saved)

        #expect(await storedWallets(repositories)[Sample.cash.id]?.balance == 50_000)
    }

    @Test func failedSaveCanBeTriedAgain() {
        let editor = TransactionEditorModel(
            mode: .create, wallets: [Sample.cash], categories: [food],
            repository: RejectingTransactionRepository(stored: []), userID: Sample.user,
            latestVersion: { _ in nil }, didSave: { _, _ in Issue.record("Nothing was saved") }
        )
        editor.amountText = "1000"
        editor.categoryId = food.id

        #expect(editor.save() == .failed)
        #expect(editor.save() == .failed)
    }

    @Test(arguments: ["", "0", "-5", "abc", "1.5e3"])
    func amountMustBePositiveWholeNumber(text: String) {
        let editor = makeEditor(.create)
        editor.categoryId = food.id
        editor.amountText = text

        #expect(editor.amount == nil)
        #expect(!editor.canSave)
        #expect(editor.save() == .invalid)
    }

    @Test func changingKindClearsCategoryOfTheOtherKind() {
        let editor = makeEditor(.create)
        editor.categoryId = food.id

        editor.kind = .income

        #expect(editor.categoryId == nil)
        #expect(editor.availableCategories.map(\.id) == [salary.id])
    }

    @Test func archivedCategoriesAreHiddenUnlessAlreadyChosen() {
        let fresh = makeEditor(.create)
        #expect(fresh.availableCategories.map(\.id) == [food.id])

        var old = transaction("t", 10_000, date: Sample.date(2026, 12, 1))
        old.categoryId = oldHobby.id
        let editing = makeEditor(.edit(old))
        #expect(editing.availableCategories.map(\.id) == [food.id, oldHobby.id])
        #expect(editing.canSave)
    }

    @Test func offersChildrenUnderTheirParentAndAcceptsBoth() {
        let bakery = LedgerCore.Category(id: .init(rawValue: "bakery"), name: "Bakery", kind: .expense, icon: "bag", colorHex: "#FF9500", parentId: food.id)
        let editor = TransactionEditorModel(
            mode: .create, wallets: [Sample.cash], categories: [bakery, food, salary],
            repository: repositories.transactions, userID: Sample.user, latestVersion: { _ in nil }
        )
        editor.amountText = "1000"
        #expect(editor.categoryGroups.map { $0.all.map(\.name) } == [["Food", "Bakery"]])

        editor.categoryId = food.id
        #expect(editor.canSave)
        #expect(editor.selectedParent == nil)

        editor.categoryId = bakery.id
        #expect(editor.canSave)
        #expect(editor.selectedParent?.id == food.id)
    }

    @Test func editMovesMoneyBetweenWallets() async throws {
        let original = transaction("t", 30_000, date: Sample.date(2026, 12, 10))
        try repositories.transactions.add(original)
        let editor = makeEditor(.edit(original), latestVersion: { _ in original })
        #expect(editor.amountText == "30000")

        editor.walletId = Sample.bank.id
        editor.amountText = "50000"
        #expect(editor.save() == .saved)

        let wallets = await storedWallets(repositories)
        #expect(wallets[Sample.cash.id]?.balance == 100_000)
        #expect(wallets[Sample.bank.id]?.balance == 950_000)
    }

    /// The stale `old` risk found in T6: the form must not compute the balance change from the
    /// copy it was opened with if the transaction changed while it was open.
    @Test func editUsesTheStoredVersionNotTheOneTheFormOpenedWith() async throws {
        let opened = transaction("t", 10_000, date: Sample.date(2026, 12, 10))
        try repositories.transactions.add(opened)
        let list = TransactionListModel(repositories: repositories, userID: Sample.user, calendar: Sample.calendar, now: Sample.date(2026, 12, 17))
        let editor = makeEditor(.edit(opened), latestVersion: { list.latestVersion(of: $0) })

        await observing(list.observeTransactions) {
            await waitUntil { list.hasLoaded }
            // Another edit lands while the form is open (e.g. from another device).
            var changedElsewhere = opened
            changedElsewhere.amount = 30_000
            try? repositories.transactions.update(changedElsewhere, replacing: opened)
            await waitUntil { list.latestVersion(of: opened.id)?.amount == 30_000 }

            editor.amountText = "50000"
            #expect(editor.save() == .saved)
        }

        // 100,000 - 50,000. With the stale copy it would be 100,000 - 70,000.
        #expect(await storedWallets(repositories)[Sample.cash.id]?.balance == 50_000)
    }

    @Test func editAfterDeleteIsRefused() async throws {
        let opened = transaction("t", 10_000, date: Sample.date(2026, 12, 10))
        try repositories.transactions.add(opened)
        try repositories.transactions.delete(opened)
        let editor = makeEditor(.edit(opened), latestVersion: { _ in nil })

        #expect(editor.save() == .deleted)
        #expect(await storedWallets(repositories)[Sample.cash.id]?.balance == 100_000)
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

/// Serves a fixed list and rejects every write.
private struct RejectingTransactionRepository: TransactionRepository {
    let stored: [LedgerTransaction]

    func transactions(in month: MonthKey) -> AsyncThrowingStream<[LedgerTransaction], any Error> {
        AsyncThrowingStream { $0.yield(stored) }
    }

    func add(_ transaction: LedgerTransaction) throws { throw TestError() }
    func update(_ transaction: LedgerTransaction, replacing old: LedgerTransaction) throws { throw TestError() }
    func delete(_ transaction: LedgerTransaction) throws { throw TestError() }
}
