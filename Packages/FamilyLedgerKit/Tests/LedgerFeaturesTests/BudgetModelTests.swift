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

private func budget(_ category: String, _ month: MonthKey, _ limit: Money, isRemoved: Bool = false) -> Budget {
    Budget(categoryId: .init(rawValue: category), month: month, limit: limit, isRemoved: isRemoved)
}

private func expense(
    _ id: String, _ category: String, _ amount: Money, on date: Date = Sample.date(2026, 12, 10), kind: TransactionKind = .expense
) -> LedgerTransaction {
    LedgerTransaction(
        id: .init(rawValue: id), amount: amount, kind: kind, walletId: Sample.cash.id,
        categoryId: .init(rawValue: category), date: date, createdBy: Sample.user, createdAt: date, updatedAt: date
    )
}

private let december = MonthKey(date: Sample.date(2026, 12, 1), calendar: Sample.calendar)
private let january = december.next
private let february = january.next

private let categories = [
    category("beauty", parent: "shopping"), category("food"), category("rent", parent: "bills"),
    category("bills"), category("salary", kind: .income), category("shopping"),
].sortedByName()

@MainActor
struct BudgetListModelTests {
    let store = InMemoryLedgerStore(wallets: [Sample.cash], categories: categories, calendar: Sample.calendar)
    var repositories: LedgerRepositories { .inMemory(store: store) }

    private func makeModel(
        budgets: (any BudgetRepository)? = nil, categories: (any CategoryRepository)? = nil,
        transactions: (any TransactionRepository)? = nil
    ) -> BudgetListModel {
        BudgetListModel(
            repositories: LedgerRepositories(
                wallets: repositories.wallets,
                categories: categories ?? repositories.categories,
                transactions: transactions ?? repositories.transactions,
                budgets: budgets ?? repositories.budgets, recurringRules: repositories.recurringRules
            ),
            calendar: Sample.calendar, now: Sample.date(2026, 12, 17)
        )
    }

    /// Category, then percent; `?` while nothing is known about the spending.
    private func spending(_ model: BudgetListModel) -> [String] {
        model.rows.map { "\($0.category.name) \($0.progress.map { "\($0.percent)" } ?? "?")" }
    }

    /// `>` marks a child, `-` a parent without a limit.
    private func rows(_ model: BudgetListModel) -> [String] {
        model.rows.map { "\($0.isChild ? "> " : "")\($0.category.name) \($0.limit.map { "\($0.minorUnits)" } ?? "-")" }
    }

    @Test func aBudgetAppliesFromItsMonthOnUntilTheNextOne() async throws {
        let model = makeModel()
        try await observing(model.observeCategories) {
            try await observing(model.observeBudgets) {
                await waitUntil { model.hasLoaded }
                #expect(model.month == december)
                #expect(model.rows.isEmpty)

                try repositories.budgets.save(budget("food", december, 2_000))
                try repositories.budgets.save(budget("food", february, 3_000))
                // Until the second one is here too: each arrives on its own.
                await waitUntil { model.resolver.limits(in: february).values.contains(3_000) }
                #expect(rows(model) == ["food 2000"])
            }
        }
        // Without any stream: the budgets of all months are already here.
        model.showNextMonth()
        #expect(model.hasLoaded)
        #expect(rows(model) == ["food 2000"])
        model.showNextMonth()
        #expect(rows(model) == ["food 3000"])
        for _ in 0..<3 { model.showPreviousMonth() }
        #expect(model.month == december.previous)
        #expect(rows(model).isEmpty)
    }

    @Test func childrenAreBelowTheirParent() async throws {
        for budget in [budget("rent", december, 3), budget("bills", december, 5), budget("beauty", december, 1), budget("food", december, 2)] {
            try repositories.budgets.save(budget)
        }
        let model = makeModel()
        await observing(model.observeCategories) {
            await observing(model.observeBudgets) {
                await waitUntil { model.hasLoaded }
            }
        }
        // Shopping itself has no budget.
        #expect(rows(model) == ["bills 5", "> rent 3", "food 2", "shopping -", "> beauty 1"])
    }

    @Test func hiddenCategoriesStayAndFollowTheirParent() async throws {
        try repositories.budgets.save(budget("food", december, 2))
        try repositories.budgets.save(budget("beauty", december, 1))
        let model = makeModel()
        try await observing(model.observeCategories) {
            try await observing(model.observeBudgets) {
                try repositories.categories.update(category("food", isArchived: true))
                try repositories.categories.update(category("shopping", isArchived: true))
                try repositories.categories.update(category("beauty", parent: "food"))
                await waitUntil { rows(model) == ["food 2", "> beauty 1"] }
            }
        }
    }

    /// The app never writes the last two, but the security rules do not prevent them.
    @Test func removedBudgetsAndOtherCategoriesAreNotShown() async throws {
        try repositories.budgets.save(budget("food", december, 2, isRemoved: true))
        try repositories.budgets.save(budget("nowhere", december, 2))
        try repositories.budgets.save(budget("salary", december, 2))
        let model = makeModel()
        await observing(model.observeCategories) {
            await observing(model.observeBudgets) {
                await waitUntil { model.hasLoaded }
            }
        }
        #expect(model.rows.isEmpty)
    }

    /// Unlike a hidden parent, it is hidden by itself.
    @Test func aHiddenChildStaysBelowItsParent() async throws {
        try repositories.budgets.save(budget("beauty", december, 1))
        try repositories.categories.update(category("beauty", isArchived: true, parent: "shopping"))
        let model = makeModel()
        await observing(model.observeCategories) {
            await observing(model.observeBudgets) {
                await waitUntil { model.hasLoaded }
            }
        }
        #expect(rows(model) == ["shopping -", "> beauty 1"])
    }

    // MARK: What arrives first

    @Test(arguments: [true, false])
    func waitsForBothStreamsInAnyOrder(budgetsFirst: Bool) async {
        let budgets = ManualBudgetRepository()
        let manualCategories = ManualCategoryRepository()
        let model = makeModel(budgets: budgets, categories: manualCategories)

        await observing(model.observeCategories) {
            await observing(model.observeBudgets) {
                await waitUntil { budgets.stream.isObserved && manualCategories.stream.isObserved }
                if budgetsFirst {
                    budgets.stream.send([budget("food", december, 2)])
                    await waitUntil { !model.resolver.limits(in: december).isEmpty }
                } else {
                    manualCategories.stream.send(categories)
                    await waitUntil { !model.categories.isEmpty }
                }
                #expect(!model.hasLoaded)

                // The month changes before the rest is here.
                model.showNextMonth()
                if budgetsFirst {
                    manualCategories.stream.send(categories)
                } else {
                    budgets.stream.send([budget("food", december, 2), budget("bills", february, 5)])
                }
                await waitUntil { model.hasLoaded }
                #expect(rows(model) == ["food 2"])
            }
        }
    }

    @Test func failureOfEitherStreamIsShownUntilReloaded() async {
        for failsBudgets in [true, false] {
            let budgets = ManualBudgetRepository()
            let manualCategories = ManualCategoryRepository()
            let model = makeModel(budgets: budgets, categories: manualCategories)
            func load() {
                budgets.stream.send([budget("food", december, 2)])
                manualCategories.stream.send(categories)
            }

            let tasks = [Task { await model.observeBudgets() }, Task { await model.observeCategories() }]
            await waitUntil { budgets.stream.isObserved && manualCategories.stream.isObserved }
            load()
            await waitUntil { model.hasLoaded }

            // After the limits are on screen: they would never change again.
            if failsBudgets { budgets.stream.fail() } else { manualCategories.stream.fail() }
            await waitUntil { model.loadFailed }
            #expect(!model.hasLoaded)

            // The other stream starting again must not hide this failure.
            tasks.forEach { $0.cancel() }
            await observing(failsBudgets ? model.observeCategories : model.observeBudgets) {
                try? await Task.sleep(for: .milliseconds(30))
                #expect(model.loadFailed)
            }

            let attempt = model.attempt
            model.reload()
            #expect(model.attempt != attempt)
            await observing(failsBudgets ? model.observeBudgets : model.observeCategories) {
                await waitUntil { model.hasLoaded }
                #expect(rows(model) == ["food 2"])
            }
        }
    }

    // MARK: Spending

    @Test func showsWhatWasSpentAndFollowsEveryChange() async throws {
        try repositories.budgets.save(budget("shopping", december, 1_000))
        try repositories.budgets.save(budget("beauty", december, 500))
        try repositories.budgets.save(budget("food", december, 1_000))
        let model = makeModel()
        try await observing(model.observeCategories) {
            try await observing(model.observeBudgets) {
                try await observing(model.observeTransactions) {
                    await waitUntil { spending(model) == ["food 0", "shopping 0", "beauty 0"] }

                    // In a child: counts for the parent too. Income does not count.
                    let soap = expense("soap", "beauty", 400)
                    try repositories.transactions.add(soap)
                    try repositories.transactions.add(expense("refund", "food", 900, kind: .income))
                    await waitUntil { spending(model) == ["food 0", "shopping 40", "beauty 80"] }
                    #expect(model.rows.map(\.progress?.level) == [.normal, .normal, .warning])

                    // Moved to another category, then to another month, then back and deleted.
                    let moved = expense("soap", "food", 400)
                    try repositories.transactions.update(moved, replacing: soap)
                    await waitUntil { spending(model) == ["food 40", "shopping 0", "beauty 0"] }
                    let later = expense("soap", "food", 400, on: Sample.date(2027, 1, 5))
                    try repositories.transactions.update(later, replacing: moved)
                    await waitUntil { spending(model) == ["food 0", "shopping 0", "beauty 0"] }
                    try repositories.transactions.update(moved, replacing: later)
                    await waitUntil { spending(model).first == "food 40" }
                    try repositories.transactions.delete(moved)
                    await waitUntil { spending(model).first == "food 0" }
                }
            }
        }
    }

    @Test func aParentWithoutALimitHasNoSpending() async throws {
        try repositories.budgets.save(budget("beauty", december, 500))
        try repositories.transactions.add(expense("soap", "beauty", 500))
        let model = makeModel()
        await observing(model.observeCategories) {
            await observing(model.observeBudgets) {
                await observing(model.observeTransactions) {
                    await waitUntil { spending(model) == ["shopping ?", "beauty 100"] }
                }
            }
        }
    }

    /// The limits do not wait for the transactions, and never stand next to those of another month.
    @Test func neverShowsTheSpendingOfAnotherMonth() async {
        let budgets = ManualBudgetRepository()
        let transactions = ManualTransactionRepository()
        let model = makeModel(budgets: budgets, transactions: transactions)

        await observing(model.observeCategories) {
            await observing(model.observeBudgets) {
                await waitUntil { budgets.stream.isObserved }
                budgets.stream.send([budget("food", december, 1_000)])
                await waitUntil { model.hasLoaded }
                #expect(rows(model) == ["food 1000"])
                #expect(spending(model) == ["food ?"])

                // Kept running after the month changes, to deliver a late value.
                await observing(model.observeTransactions) {
                    await waitUntil { transactions.isObserved(december) }
                    transactions.send([expense("a", "food", 500)], in: december)
                    await waitUntil { spending(model) == ["food 50"] }

                    model.showNextMonth()
                    #expect(rows(model) == ["food 1000"])
                    #expect(spending(model) == ["food ?"])

                    await observing(model.observeTransactions) {
                        await waitUntil { transactions.isObserved(january) }
                        transactions.send([expense("b", "food", 100, on: Sample.date(2027, 1, 2))], in: january)
                        await waitUntil { spending(model) == ["food 10"] }
                        transactions.send([expense("a", "food", 900)], in: december)
                        try? await Task.sleep(for: .milliseconds(30))
                        #expect(spending(model) == ["food 10"])
                    }
                }
            }
        }
    }

    @Test func aFailureOfTheTransactionsIsShownForTheirMonthOnly() async {
        let transactions = ManualTransactionRepository()
        let model = makeModel(transactions: transactions)

        await observing(model.observeCategories) {
            await observing(model.observeBudgets) {
                await waitUntil { model.hasLoaded }
                await observing(model.observeTransactions) {
                    await waitUntil { transactions.isObserved(december) }
                    transactions.finish(december, throwing: TestError())
                    await waitUntil { model.loadFailed }
                    #expect(!model.hasLoaded)
                }

                let load = model.transactionsLoad
                model.reload()
                #expect(model.transactionsLoad != load)
                await observing(model.observeTransactions) {
                    await waitUntil { model.hasLoaded }
                    // Fails after the month was left.
                    model.showNextMonth()
                    transactions.finish(december, throwing: TestError())
                    try? await Task.sleep(for: .milliseconds(30))
                    #expect(!model.loadFailed)
                }
            }
        }
    }

    @Test(arguments: [
        (Money(minorUnits: 50), "food, limit 100, spent 50%: 50, 50 left"),
        (80, "food, limit 100, spent 80%: 80, 20 left, close to the limit"),
        (100, "food, limit 100, spent 100%: 100, 0 left, limit reached"),
        (115, "food, limit 100, spent 115%: 115, 15 over"),
    ])
    func readsARowAsOneSentence(spent: Money, expected: String) {
        let row = BudgetListModel.Row(
            category: category("food"), isChild: false, limit: 100, progress: SpendingProgress(spent: spent, of: 100)
        )
        // The place of the currency symbol follows the region of the device.
        let text = row.spokenText.replacing(/₫\u{a0}?|\u{a0}₫/, with: "")
        #expect(text == expected)
    }

    @Test func readsARowWithoutSpending() {
        let parent = BudgetListModel.Row(category: category("shopping"), isChild: false, limit: nil, progress: nil)
        #expect(parent.spokenText == "shopping, No limit")
        let loading = BudgetListModel.Row(category: category("food"), isChild: false, limit: 1_000, progress: nil)
        #expect(loading.spokenText.contains("limit"))
        #expect(!loading.spokenText.contains("spent"))
    }

    @Test func keepsItsOwnMonthAndFollowsANewOne() {
        let model = makeModel()
        let report = ReportModel(repositories: repositories, calendar: Sample.calendar, now: Sample.date(2026, 12, 17))
        model.followCurrentMonth(now: Sample.date(2027, 1, 1))
        #expect(model.month == january)
        model.showNextMonth()
        model.followCurrentMonth(now: Sample.date(2027, 1, 2))
        #expect(model.month == february)
        #expect(report.month == december)
    }

    @Test func showsTheCurrentMonthOnRequest() {
        let model = makeModel()
        model.showPreviousMonth()
        model.showCurrentMonth(now: Sample.date(2026, 12, 17))
        #expect(model.month == december)
        // From here on it follows a new month again.
        model.followCurrentMonth(now: Sample.date(2027, 1, 1))
        #expect(model.month == january)
    }
}

@MainActor
struct BudgetEditorModelTests {
    let store = InMemoryLedgerStore(categories: categories, calendar: Sample.calendar)
    var repository: InMemoryBudgetRepository { InMemoryBudgetRepository(store: store) }

    private func makeModel(
        _ stored: [Budget] = [], editing: String? = nil, month: MonthKey = december,
        categories: [LedgerCore.Category] = categories, repository: (any BudgetRepository)? = nil
    ) -> BudgetEditorModel {
        BudgetEditorModel(
            mode: editing.map { .edit(.init(rawValue: $0)) } ?? .create, month: month,
            resolver: BudgetResolver(stored), categories: categories, repository: repository ?? self.repository
        )
    }

    private func stored() async throws -> [Budget] {
        var iterator = repository.budgets().makeAsyncIterator()
        return try await iterator.next() ?? []
    }

    @Test func savesOneBudgetForTheMonthOfTheForm() async throws {
        let model = makeModel(month: january)
        model.categoryId = .init(rawValue: "beauty")
        model.limitText = "1.500.000"
        #expect(model.selectedParent?.name == "shopping")
        #expect(model.save())

        // A second tap while the form closes.
        model.limitText = "9"
        #expect(model.save())

        let budgets = try await stored()
        #expect(budgets.map(\.id.rawValue) == ["beauty_2027-01"])
        #expect(budgets.first?.limit == 1_500_000)
        #expect(budgets.first?.isRemoved == false)
    }

    @Test(arguments: ["", "0", "000", "-5", "abc", "12a", "1000000000000000"])
    func invalidLimitCannotBeSaved(text: String) async throws {
        let model = makeModel()
        model.categoryId = .init(rawValue: "food")
        model.limitText = text
        #expect(!model.canSave)
        #expect(!model.save())
        #expect(try await stored().isEmpty)
    }

    @Test func largestLimitAndMissingCategory() {
        let model = makeModel()
        model.limitText = "999999999999999"
        #expect(model.limit == MoneyInput.maximum)
        #expect(!model.canSave)
        #expect(!model.save())
        model.categoryId = .init(rawValue: "food")
        #expect(model.canSave)
    }

    @Test func offersVisibleExpenseCategoriesAndDimsThoseWithALimit() {
        let hidden = [category("food", isArchived: true)] + categories.filter { $0.name != "food" }
        let model = makeModel(
            [budget("shopping", december, 1), budget("bills", december, 1), budget("bills", january, 1, isRemoved: true)],
            month: january, categories: hidden
        )
        #expect(Set(model.categoryGroups.flatMap(\.all).map(\.name)) == ["bills", "rent", "shopping", "beauty"])
        // Bills was removed from January on, so it can be set again.
        #expect(model.unavailableCategories == [.init(rawValue: "shopping")])

        let earlier = makeModel([budget("bills", december, 1), budget("bills", january, 1, isRemoved: true)])
        #expect(earlier.unavailableCategories == [.init(rawValue: "bills")])
    }

    @Test func tellsWhichLaterBudgetTakesOver() {
        let model = makeModel([budget("food", february, 3), budget("beauty", january, 1)])
        #expect(model.nextChange == nil)
        model.categoryId = .init(rawValue: "food")
        #expect(model.nextChange == february)
        model.categoryId = .init(rawValue: "beauty")
        #expect(model.nextChange == january)
        model.categoryId = .init(rawValue: "bills")
        #expect(model.nextChange == nil)
    }

    @Test func rejectedWriteCanBeTriedAgain() {
        let model = makeModel(repository: ManualBudgetRepository())
        model.categoryId = .init(rawValue: "food")
        model.limitText = "5"
        #expect(!model.save())
        #expect(!model.save())
        #expect(model.canSave)
    }

    // MARK: Editing

    @Test func changingALimitKeepsEarlierMonths() async throws {
        // February still has the limit set in December.
        try repository.save(budget("beauty", december, 2_000_000))
        let model = makeModel(try await stored(), editing: "beauty", month: february)
        #expect(!model.isNew)
        #expect(model.selectedCategory?.name == "beauty")
        #expect(model.selectedParent?.name == "shopping")
        #expect(model.limitText == "2000000")

        model.limitText = "3.000.000"
        #expect(model.save())

        let budgets = try await stored()
        #expect(Set(budgets.map(\.id.rawValue)) == ["beauty_2026-12", "beauty_2027-02"])
        let resolver = BudgetResolver(budgets)
        let limits = [december, january, february, february.next].map { resolver.limits(in: $0)[.init(rawValue: "beauty")] }
        #expect(limits == [2_000_000, 2_000_000, 3_000_000, 3_000_000])
    }

    @Test(arguments: ["2000000", "2.000.000"])
    func anUnchangedLimitWritesNothing(text: String) async throws {
        let model = makeModel([budget("food", december, 2_000_000)], editing: "food", month: january)
        model.limitText = text
        #expect(model.canSave)
        #expect(model.save())
        // Too late: the form is closing.
        #expect(model.remove())
        #expect(try await stored().isEmpty)
    }

    /// Not what is in the field, valid or not.
    @Test(arguments: ["7", "abc"])
    func removingKeepsTheLimitThatEnded(text: String) async throws {
        try repository.save(budget("food", december, 2))
        let model = makeModel(try await stored(), editing: "food", month: february)
        model.limitText = text
        #expect(model.remove())
        // A second tap while the form closes.
        model.limitText = "9"
        #expect(model.remove())
        #expect(model.save())

        let budgets = try await stored()
        let removed = try #require(budgets.first { $0.month == february })
        #expect(budgets.count == 2)
        #expect(removed.isRemoved)
        #expect(removed.limit == 2)
        let resolver = BudgetResolver(budgets)
        #expect([january, february, february.next].map { resolver.limits(in: $0).count } == [1, 0, 0])
    }

    @Test func aRemovedBudgetCanBeSetAgainInTheSameMonth() async throws {
        try repository.save(budget("food", december, 2))
        #expect(makeModel(try await stored(), editing: "food").remove())

        let model = makeModel(try await stored())
        #expect(model.unavailableCategories.isEmpty)
        model.categoryId = .init(rawValue: "food")
        // The same limit as before: here it is a change.
        model.limitText = "2"
        #expect(model.save())

        let budgets = try await stored()
        #expect(budgets.map(\.id.rawValue) == ["food_2026-12"])
        #expect(budgets.first?.isRemoved == false)
    }

    @Test func editingALimitTellsWhichLaterBudgetTakesOver() {
        let model = makeModel([budget("food", december, 2), budget("food", february, 3)], editing: "food")
        #expect(model.nextChange == february)
    }

    /// Food is removed in February and set again in March; the last document must not decide.
    @Test func tellsWhetherTheNextChangeIsARemoval() {
        let stored = [
            budget("food", december, 2), budget("food", february, 2, isRemoved: true), budget("food", february.next, 4),
            budget("beauty", january, 1, isRemoved: true), budget("beauty", february, 3),
        ]
        #expect(makeModel(stored, editing: "food").isRemovedAtNextChange)
        #expect(makeModel(stored, editing: "food", month: january).isRemovedAtNextChange)
        #expect(!makeModel(stored, editing: "food", month: february.next).isRemovedAtNextChange)

        let model = makeModel(stored)
        #expect(!model.isRemovedAtNextChange)
        model.categoryId = .init(rawValue: "beauty")
        #expect(model.isRemovedAtNextChange)
        model.categoryId = .init(rawValue: "bills")
        #expect(!model.isRemovedAtNextChange)

        let inJanuary = makeModel(stored, month: january)
        inJanuary.categoryId = .init(rawValue: "beauty")
        #expect(!inJanuary.isRemovedAtNextChange)
    }

    @Test func aHiddenCategoryCanBeEditedAndRemoved() async throws {
        let hidden = [category("food", isArchived: true)] + categories.filter { $0.name != "food" }
        let model = makeModel([budget("food", december, 2)], editing: "food", categories: hidden)
        #expect(model.selectedCategory?.name == "food")
        #expect(model.remove())
        #expect(try await stored().map(\.isRemoved) == [true])
    }

    @Test func rejectedRemovalCanBeTriedAgain() {
        let model = makeModel([budget("food", december, 2)], editing: "food", repository: ManualBudgetRepository())
        #expect(!model.remove())
        #expect(!model.remove())
    }

    @Test func aNewBudgetHasNothingToRemove() async throws {
        let model = makeModel()
        #expect(model.isNew)
        model.categoryId = .init(rawValue: "food")
        model.limitText = "5"
        #expect(!model.remove())
        #expect(try await stored().isEmpty)
    }
}
