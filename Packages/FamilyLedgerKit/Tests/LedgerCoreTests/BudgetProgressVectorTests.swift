import Foundation
import Testing
@testable import LedgerCore

struct BudgetProgressVectorTests {
    struct File: Decodable {
        let levels: [Progress]
        let cases: [Case]
    }

    struct Progress: Decodable, Sendable, Equatable, CustomTestStringConvertible {
        let spent: Money
        let limit: Money
        let left: Money
        let percent: Int64
        let level: String

        var testDescription: String { "\(spent.minorUnits) of \(limit.minorUnits)" }

        init(_ progress: SpendingProgress) {
            spent = progress.spent
            limit = progress.limit
            left = progress.left
            percent = progress.percent
            level = progress.level.rawValue
        }
    }

    struct Case: Decodable, Sendable, CustomTestStringConvertible {
        let name: String
        let categories: [CategoryTreeVectorTests.Case.Stored]
        let limits: [String: Money]
        let transactions: [MonthlyReportVectorTests.Case.Transaction]
        let expected: [String: Progress]
        let exceededCount: Int

        var testDescription: String { name }
    }

    @Test func fileHasCases() throws {
        let file = try VectorFile.load("budget-progress", as: File.self)
        #expect(!file.levels.isEmpty)
        #expect(!file.cases.isEmpty)
    }

    @Test(arguments: try VectorFile.load("budget-progress", as: File.self).levels)
    func matchesLevelVector(_ vector: Progress) throws {
        let progress = try #require(SpendingProgress(spent: vector.spent, of: vector.limit))
        #expect(Progress(progress) == vector)
    }

    @Test(arguments: try VectorFile.load("budget-progress", as: File.self).cases)
    func matchesVector(_ vector: Case) {
        let budgets = MonthlyBudgets(
            limits: Dictionary(uniqueKeysWithValues: vector.limits.map { (.init(rawValue: $0.key), $0.value) }),
            transactions: vector.transactions.map(\.model), categories: vector.categories.map(\.model)
        )
        let progress = budgets.progress.map { ($0.key.rawValue, Progress($0.value)) }
        #expect(Dictionary(uniqueKeysWithValues: progress) == vector.expected)
        #expect(budgets.exceededCount == vector.exceededCount)
    }

    /// A month without income, or a stored limit that the security rules should have rejected.
    @Test(arguments: [Money.zero, -1])
    func needsAPositiveLimit(limit: Money) {
        #expect(SpendingProgress(spent: 50_000, of: limit) == nil)
    }
}
