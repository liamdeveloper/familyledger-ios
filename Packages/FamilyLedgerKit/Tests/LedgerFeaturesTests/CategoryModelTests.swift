import LedgerCore
import SwiftUI
import Testing
@testable import LedgerFeatures

@MainActor
struct CategoryListModelTests {
    let food = LedgerCore.Category(id: .init(rawValue: "food"), name: "Food", kind: .expense, icon: "food", colorHex: "#FF9500")
    let bills = LedgerCore.Category(id: .init(rawValue: "bills"), name: "Bills", kind: .expense, icon: "electricity", colorHex: "#FFCC00")
    let oldHobby = LedgerCore.Category(id: .init(rawValue: "hobby"), name: "Hobby", kind: .expense, icon: "movie", colorHex: "#5856D6", isArchived: true)
    let salary = LedgerCore.Category(id: .init(rawValue: "salary"), name: "Salary", kind: .income, icon: "cash", colorHex: "#34C759")

    @Test func filtersByKindAndHiddenStateKeepingNameOrder() async {
        let store = InMemoryLedgerStore(categories: [food, bills, oldHobby, salary])
        let model = CategoryListModel(repository: InMemoryCategoryRepository(store: store))

        await observing(model.observe) {
            await waitUntil { model.hasLoaded }
        }

        #expect(model.kind == .expense)
        #expect(model.visibleGroups.map(\.category.name) == ["Bills", "Food"])
        #expect(model.hiddenGroups.map(\.category.name) == ["Hobby"])

        model.kind = .income
        #expect(model.visibleGroups.map(\.category.name) == ["Salary"])
        #expect(model.hiddenGroups.isEmpty)
    }

    @Test func hideAndShow() async {
        let store = InMemoryLedgerStore(categories: [food, bills])
        let model = CategoryListModel(repository: InMemoryCategoryRepository(store: store))

        await observing(model.observe) {
            await waitUntil { model.hasLoaded }
            model.setArchived(true, for: food)
            await waitUntil { model.hiddenGroups.map(\.id) == [food.id] }
            #expect(model.visibleGroups.map(\.id) == [bills.id])

            model.setArchived(false, for: model.hiddenGroups[0].category)
            await waitUntil { model.hiddenGroups.isEmpty }
        }
        #expect(!model.writeFailed)
    }

    @Test func hidingAParentWritesOnlyTheParent() async throws {
        let rent = LedgerCore.Category(name: "Rent", kind: .expense, icon: "house", colorHex: "#FFCC00", parentId: bills.id)
        let store = InMemoryLedgerStore(categories: [bills, rent])
        let model = CategoryListModel(repository: InMemoryCategoryRepository(store: store))

        await observing(model.observe) {
            await waitUntil { model.hasLoaded }
            #expect(model.visibleGroups.first?.children.map(\.name) == ["Rent"])
            model.setArchived(true, for: bills)
            await waitUntil { model.visibleGroups.isEmpty }
        }

        #expect(model.hiddenGroups.map(\.all.count) == [2])
        #expect(model.categories.first { $0.id == rent.id }?.isArchived == false)
    }

    @Test func rejectedWriteIsReported() {
        let model = CategoryListModel(repository: InMemoryCategoryRepository(store: InMemoryLedgerStore()))

        model.setArchived(true, for: food)

        #expect(model.writeFailed)
    }

    @Test func loadingAgainClearsTheFailure() async {
        let model = CategoryListModel(repository: RecoveringCategoryRepository(store: InMemoryLedgerStore(categories: [food])))
        await model.observe()
        #expect(model.loadFailed)

        await observing(model.observe) {
            await waitUntil { model.hasLoaded }
        }

        #expect(!model.loadFailed)
        #expect(model.visibleGroups.map(\.id) == [food.id])
    }
}

@MainActor
struct CategoryEditorModelTests {
    @Test func createsCategoryOfTheChosenKind() async throws {
        let repository = InMemoryCategoryRepository(store: InMemoryLedgerStore())
        let model = CategoryEditorModel(mode: .create(.income), categories: [], repository: repository)
        #expect(model.isNew)
        #expect(!model.canSave)

        model.name = " Freelance "
        model.icon = "briefcase"
        model.colorHex = "#007AFF"
        #expect(model.save())

        var iterator = repository.categories().makeAsyncIterator()
        let saved = try #require(try await iterator.next()?.first)
        #expect(saved.name == "Freelance")
        #expect(saved.kind == .income)
        #expect(saved.icon == "briefcase")
        #expect(saved.colorHex == "#007AFF")
        #expect(!saved.isDefault)
        #expect(!saved.isArchived)
    }

    @Test func newCategoryStoresAnIconCode() async throws {
        let repository = InMemoryCategoryRepository(store: InMemoryLedgerStore())
        let model = CategoryEditorModel(mode: .create(.expense), categories: [], repository: repository)
        model.name = "Lunch"
        #expect(model.save())

        var iterator = repository.categories().makeAsyncIterator()
        #expect(try await iterator.next()?.first?.icon == "food")
    }

    @Test func editingKeepsAnIconFromANewerApp() async throws {
        let space = LedgerCore.Category(name: "Space", kind: .expense, icon: "rocket", colorHex: "#34C759")
        let repository = InMemoryCategoryRepository(store: InMemoryLedgerStore(categories: [space]))
        let model = CategoryEditorModel(mode: .edit(space), categories: [space], repository: repository)
        model.name = "Trips"
        #expect(model.save())

        var iterator = repository.categories().makeAsyncIterator()
        let saved = try #require(try await iterator.next()?.first)
        #expect(saved.name == "Trips")
        #expect(saved.icon == "rocket")
    }

    @Test func savingTwiceAddsOneCategory() async throws {
        let repository = InMemoryCategoryRepository(store: InMemoryLedgerStore())
        let model = CategoryEditorModel(mode: .create(.expense), categories: [], repository: repository)
        model.name = "Coffee"

        #expect(model.save())
        #expect(model.save())

        var iterator = repository.categories().makeAsyncIterator()
        #expect(try await iterator.next()?.count == 1)
    }

    @Test func editKeepsKindIdentityAndDefaultFlag() async throws {
        let groceries = LedgerCore.Category(name: "Groceries", kind: .expense, icon: "cart", colorHex: "#34C759", isDefault: true)
        let repository = InMemoryCategoryRepository(store: InMemoryLedgerStore(categories: [groceries]))
        let model = CategoryEditorModel(mode: .edit(groceries), categories: [groceries], repository: repository)
        #expect(model.name == "Groceries")
        #expect(model.kind == .expense)

        model.name = "Market"
        model.colorHex = "#FF3B30"
        #expect(model.save())

        var iterator = repository.categories().makeAsyncIterator()
        let saved = try #require(try await iterator.next()?.first)
        #expect(saved.id == groceries.id)
        #expect(saved.name == "Market")
        #expect(saved.colorHex == "#FF3B30")
        #expect(saved.kind == .expense)
        #expect(saved.isDefault)
    }

    private let bills = LedgerCore.Category(id: .init(rawValue: "bills"), name: "Bills", kind: .expense, icon: "electricity", colorHex: "#FFCC00")
    private let food = LedgerCore.Category(id: .init(rawValue: "food"), name: "Food", kind: .expense, icon: "food", colorHex: "#FF9500")
    private let salary = LedgerCore.Category(id: .init(rawValue: "salary"), name: "Salary", kind: .income, icon: "cash", colorHex: "#34C759")
    private var rent: LedgerCore.Category {
        LedgerCore.Category(id: .init(rawValue: "rent"), name: "Rent", kind: .expense, icon: "house", colorHex: "#FFCC00", parentId: bills.id)
    }

    @Test func offersOnlyTopLevelParentsOfTheSameKind() {
        let categories = [bills, food, rent, salary]
        let repository = InMemoryCategoryRepository(store: InMemoryLedgerStore(categories: categories))

        let new = CategoryEditorModel(mode: .create(.expense), categories: categories, repository: repository)
        #expect(new.availableParents.map(\.name) == ["Bills", "Food"])
        #expect(new.parentId == nil)

        let child = CategoryEditorModel(mode: .edit(rent), categories: categories, repository: repository)
        #expect(child.availableParents.map(\.name) == ["Bills", "Food"])
        #expect(child.parentId == bills.id)

        let childless = CategoryEditorModel(mode: .edit(food), categories: categories, repository: repository)
        #expect(childless.availableParents.map(\.name) == ["Bills"])

        let parent = CategoryEditorModel(mode: .edit(bills), categories: categories, repository: repository)
        #expect(parent.hasChildren)
        #expect(parent.availableParents.isEmpty)
    }

    /// Each stored parent is invalid, so `stray` shows at the top level but `CategoryTree` does not
    /// accept it as a parent: a child put under it would show at the top level too.
    @Test(arguments: ["missing", "salary", "rent", "stray"])
    func neverOffersACategoryWithAnInvalidParent(invalidParent: String) {
        let stray = LedgerCore.Category(
            id: .init(rawValue: "stray"), name: "Stray", kind: .expense, icon: "bag", colorHex: "#FF2D55",
            parentId: .init(rawValue: invalidParent)
        )
        let categories = [bills, food, rent, salary, stray]
        let repository = InMemoryCategoryRepository(store: InMemoryLedgerStore(categories: categories))

        let new = CategoryEditorModel(mode: .create(.expense), categories: categories, repository: repository)
        #expect(new.availableParents.map(\.name) == ["Bills", "Food"])

        let edit = CategoryEditorModel(mode: .edit(food), categories: categories, repository: repository)
        #expect(edit.availableParents.map(\.name) == ["Bills"])
    }

    @Test func savingACategoryWithAnInvalidParentMakesItAvailableAsAParent() async throws {
        let stray = LedgerCore.Category(
            id: .init(rawValue: "stray"), name: "Stray", kind: .expense, icon: "bag", colorHex: "#FF2D55",
            parentId: .init(rawValue: "missing")
        )
        let repository = InMemoryCategoryRepository(store: InMemoryLedgerStore(categories: [stray]))
        let edit = CategoryEditorModel(mode: .edit(stray), categories: [stray], repository: repository)
        #expect(edit.parentId == nil)
        #expect(edit.save())

        var iterator = repository.categories().makeAsyncIterator()
        let saved = try #require(try await iterator.next())
        let new = CategoryEditorModel(mode: .create(.expense), categories: saved, repository: repository)
        #expect(new.availableParents.map(\.name) == ["Stray"])
    }

    @Test func childOfAHiddenParentKeepsItWhenSaved() async throws {
        var hiddenBills = bills
        hiddenBills.isArchived = true
        let categories = [hiddenBills, food, rent]
        let repository = InMemoryCategoryRepository(store: InMemoryLedgerStore(categories: categories))
        let model = CategoryEditorModel(mode: .edit(rent), categories: categories, repository: repository)

        #expect(model.availableParents.map(\.name) == ["Bills", "Food"])
        model.name = "House rent"
        #expect(model.save())

        var iterator = repository.categories().makeAsyncIterator()
        let saved = try await iterator.next()?.first { $0.id == rent.id }
        #expect(saved?.name == "House rent")
        #expect(saved?.parentId == bills.id)
    }

    @Test func savesAndClearsTheParent() async throws {
        let repository = InMemoryCategoryRepository(store: InMemoryLedgerStore(categories: [bills]))
        let new = CategoryEditorModel(mode: .create(.expense), categories: [bills], repository: repository)
        new.name = "Gas"
        new.parentId = bills.id
        #expect(new.save())
        var iterator = repository.categories().makeAsyncIterator()
        let gas = try #require(try await iterator.next()?.first { $0.name == "Gas" })
        #expect(gas.parentId == bills.id)

        let edit = CategoryEditorModel(mode: .edit(gas), categories: [bills, gas], repository: repository)
        edit.parentId = nil
        #expect(edit.save())
        #expect(try await iterator.next()?.first { $0.name == "Gas" }?.parentId == nil)
    }

    @Test func blankNameCannotSave() {
        let model = CategoryEditorModel(mode: .create(.expense), categories: [], repository: InMemoryCategoryRepository(store: InMemoryLedgerStore()))
        model.name = "   "

        #expect(!model.canSave)
        #expect(!model.save())
    }

    @Test func everyPaletteColorIsValidHex() {
        for hex in CategoryEditorModel.colors {
            #expect(Color.rgb(fromHex: hex) != nil, "\(hex)")
        }
    }
}

struct ColorHexTests {
    @Test func parsesRGB() throws {
        let rgb = try #require(Color.rgb(fromHex: "#FF8000"))
        #expect(rgb.red == 1)
        #expect(rgb.green == 128.0 / 255)
        #expect(rgb.blue == 0)
    }

    @Test(arguments: ["", "FF8000", "#FF800", "#FF80000", "#GG8000", "#+F8000", "#ff 800"])
    func rejectsInvalid(hex: String) {
        #expect(Color.rgb(fromHex: hex) == nil)
    }
}
