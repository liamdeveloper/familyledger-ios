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

private let december = MonthKey(date: Sample.date(2026, 12, 1), calendar: Sample.calendar)
private let january = december.next
private let february = january.next

private let categories = [
    category("beauty", parent: "shopping"), category("food"), category("rent", parent: "bills"),
    category("bills"), category("salary", kind: .income), category("shopping"),
].sortedByName()

@MainActor
struct BudgetListModelTests {
    let store = InMemoryLedgerStore(categories: categories, calendar: Sample.calendar)
    var repositories: LedgerRepositories { .inMemory(store: store) }

    private func makeModel(
        budgets: (any BudgetRepository)? = nil, categories: (any CategoryRepository)? = nil
    ) -> BudgetListModel {
        BudgetListModel(
            repositories: LedgerRepositories(
                wallets: repositories.wallets,
                categories: categories ?? repositories.categories,
                transactions: repositories.transactions,
                budgets: budgets ?? repositories.budgets
            ),
            calendar: Sample.calendar, now: Sample.date(2026, 12, 17)
        )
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
}

@MainActor
struct BudgetEditorModelTests {
    let store = InMemoryLedgerStore(categories: categories, calendar: Sample.calendar)
    var repository: InMemoryBudgetRepository { InMemoryBudgetRepository(store: store) }

    private func makeModel(
        _ stored: [Budget] = [], month: MonthKey = december, categories: [LedgerCore.Category] = categories,
        repository: (any BudgetRepository)? = nil
    ) -> BudgetEditorModel {
        BudgetEditorModel(
            month: month, resolver: BudgetResolver(stored), categories: categories, repository: repository ?? self.repository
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
}
