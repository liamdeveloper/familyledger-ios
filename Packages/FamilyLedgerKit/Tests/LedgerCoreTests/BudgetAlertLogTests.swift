import Foundation
@testable import LedgerCore
import Testing

private let food = LedgerCore.Category.ID(rawValue: "food")
private let shopping = LedgerCore.Category.ID(rawValue: "shopping")
private let december = MonthKey(date: Fixtures.date(2026, 12, 1), calendar: Fixtures.calendar)

struct BudgetAlertLogTests {
    var log = BudgetAlertLog()

    /// What is told when this much of each limit is spent.
    private mutating func told(
        _ spent: [LedgerCore.Category.ID: Money], of limit: Money = 100, in month: MonthKey = december
    ) -> [LedgerCore.Category.ID: SpendingProgress.Level] {
        let categories = spent.keys.map { LedgerCore.Category(id: $0, name: "", kind: .expense, icon: "", colorHex: "", isArchived: true) }
        let transactions = spent.map { category, amount in
            LedgerTransaction(
                amount: amount, kind: .expense, walletId: Fixtures.cash, categoryId: category,
                date: .distantPast, createdBy: Fixtures.user
            )
        }
        let budgets = MonthlyBudgets(limits: spent.mapValues { _ in limit }, transactions: transactions, categories: categories)
        return log.takeNew(from: budgets, in: month).mapValues(\.level)
    }

    @Test mutating func tellsEachLevelOnce() {
        #expect(told([food: 79]).isEmpty)
        #expect(told([food: 80]) == [food: .warning])
        #expect(told([food: 99]).isEmpty)
        #expect(told([food: 100]) == [food: .exceeded])
        #expect(told([food: 150]).isEmpty)
    }

    @Test mutating func aJumpOverBothTellsOnlyTheHigher() {
        #expect(told([food: 79]).isEmpty)
        #expect(told([food: 100]) == [food: .exceeded])
        // 80% is not told afterwards.
        #expect(told([food: 85]).isEmpty)
    }

    @Test mutating func goingDownAndUpTellsNothingAgain() {
        #expect(told([food: 80]) == [food: .warning])
        #expect(told([food: 10]).isEmpty)
        #expect(told([food: 85]).isEmpty)
        #expect(told([food: 100]) == [food: .exceeded])
        #expect(told([food: 10]).isEmpty)
        #expect(told([food: 100]).isEmpty)
    }

    @Test mutating func anotherLimitOrARemovedBudgetTellsNothingAgain() {
        #expect(told([food: 100]) == [food: .exceeded])
        #expect(told([food: 100], of: 200).isEmpty)
        #expect(told([food: 200], of: 200).isEmpty)
        #expect(told([:]).isEmpty)
        #expect(told([food: 300], of: 300).isEmpty)
    }

    @Test mutating func budgetsAreSeparate() {
        #expect(told([food: 80, shopping: 100]) == [food: .warning, shopping: .exceeded])
        #expect(told([food: 100, shopping: 100]) == [food: .exceeded])
        #expect(told([food: 100, shopping: 100]).isEmpty)
    }

    @Test mutating func aNewMonthStartsEmpty() {
        #expect(told([food: 100]) == [food: .exceeded])
        #expect(told([food: 20], in: december.next).isEmpty)
        #expect(told([food: 80], in: december.next) == [food: .warning])
        #expect(told([food: 100], in: december.next) == [food: .exceeded])
    }

    @Test mutating func survivesStoring() throws {
        #expect(told([food: 80]) == [food: .warning])
        log = try JSONDecoder().decode(BudgetAlertLog.self, from: JSONEncoder().encode(log))
        #expect(told([food: 80]).isEmpty)
        #expect(told([food: 100]) == [food: .exceeded])
    }
}
