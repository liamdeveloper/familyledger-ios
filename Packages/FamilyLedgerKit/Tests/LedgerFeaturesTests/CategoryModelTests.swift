import LedgerCore
import SwiftUI
import Testing
@testable import LedgerFeatures

@MainActor
struct CategoryListModelTests {
    let food = LedgerCore.Category(id: .init(rawValue: "food"), name: "Food", kind: .expense, icon: "fork.knife", colorHex: "#FF9500")
    let bills = LedgerCore.Category(id: .init(rawValue: "bills"), name: "Bills", kind: .expense, icon: "bolt", colorHex: "#FFCC00")
    let oldHobby = LedgerCore.Category(id: .init(rawValue: "hobby"), name: "Hobby", kind: .expense, icon: "film", colorHex: "#5856D6", isArchived: true)
    let salary = LedgerCore.Category(id: .init(rawValue: "salary"), name: "Salary", kind: .income, icon: "banknote", colorHex: "#34C759")

    @Test func filtersByKindAndArchiveStateKeepingNameOrder() async {
        let store = InMemoryLedgerStore(categories: [food, bills, oldHobby, salary])
        let model = CategoryListModel(repository: InMemoryCategoryRepository(store: store))

        await observing(model.observe) {
            await waitUntil { model.hasLoaded }
        }

        #expect(model.kind == .expense)
        #expect(model.activeCategories.map(\.name) == ["Bills", "Food"])
        #expect(model.archivedCategories.map(\.name) == ["Hobby"])

        model.kind = .income
        #expect(model.activeCategories.map(\.name) == ["Salary"])
        #expect(model.archivedCategories.isEmpty)
    }

    @Test func archiveAndRestore() async {
        let store = InMemoryLedgerStore(categories: [food, bills])
        let model = CategoryListModel(repository: InMemoryCategoryRepository(store: store))

        await observing(model.observe) {
            await waitUntil { model.hasLoaded }
            model.setArchived(true, for: food)
            await waitUntil { model.archivedCategories.map(\.id) == [food.id] }
            #expect(model.activeCategories.map(\.id) == [bills.id])

            model.setArchived(false, for: model.archivedCategories[0])
            await waitUntil { model.archivedCategories.isEmpty }
        }
        #expect(!model.writeFailed)
    }

    @Test func rejectedWriteIsReported() {
        let model = CategoryListModel(repository: InMemoryCategoryRepository(store: InMemoryLedgerStore()))

        model.setArchived(true, for: food)

        #expect(model.writeFailed)
    }
}

@MainActor
struct CategoryEditorModelTests {
    @Test func createsCategoryOfTheChosenKind() async throws {
        let repository = InMemoryCategoryRepository(store: InMemoryLedgerStore())
        let model = CategoryEditorModel(mode: .create(.income), repository: repository)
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

    @Test func editKeepsKindIdentityAndDefaultFlag() async throws {
        let groceries = LedgerCore.Category(name: "Groceries", kind: .expense, icon: "cart", colorHex: "#34C759", isDefault: true)
        let repository = InMemoryCategoryRepository(store: InMemoryLedgerStore(categories: [groceries]))
        let model = CategoryEditorModel(mode: .edit(groceries), repository: repository)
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

    @Test func blankNameCannotSave() {
        let model = CategoryEditorModel(mode: .create(.expense), repository: InMemoryCategoryRepository(store: InMemoryLedgerStore()))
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
