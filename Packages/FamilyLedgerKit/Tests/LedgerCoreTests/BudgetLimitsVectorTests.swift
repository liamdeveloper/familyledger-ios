import Foundation
import Testing
@testable import LedgerCore

struct BudgetLimitsVectorTests {
    struct File: Decodable {
        let cases: [Case]
        let ids: [IDCase]
    }

    struct Case: Decodable, Sendable, CustomTestStringConvertible {
        struct Stored: Decodable, Sendable {
            let categoryId: String
            let monthKey: String
            let limit: Money
            let isRemoved: Bool
        }

        struct Expected: Decodable, Sendable {
            let month: String
            let limits: [String: Money]
            let nextChange: [String: String]?
        }

        let name: String
        let budgets: [Stored]
        let expected: [Expected]

        var testDescription: String { name }
    }

    struct IDCase: Decodable, Sendable, CustomTestStringConvertible {
        let categoryId: String
        let monthKey: String
        let expected: String

        var testDescription: String { expected }
    }

    @Test func fileHasCases() throws {
        let file = try VectorFile.load("budget-limits", as: File.self)
        #expect(!file.cases.isEmpty)
        #expect(!file.ids.isEmpty)
    }

    @Test(arguments: try VectorFile.load("budget-limits", as: File.self).cases)
    func matchesVector(_ vector: Case) throws {
        let budgets = try vector.budgets.map {
            Budget(
                categoryId: .init(rawValue: $0.categoryId), month: try #require(MonthKey(rawValue: $0.monthKey)),
                limit: $0.limit, isRemoved: $0.isRemoved
            )
        }
        let resolver = BudgetResolver(budgets)
        for expected in vector.expected {
            let month = try #require(MonthKey(rawValue: expected.month))
            let limits = resolver.limits(in: month).map { ($0.key.rawValue, $0.value) }
            #expect(Dictionary(uniqueKeysWithValues: limits) == expected.limits, "\(month)")

            guard let nextChange = expected.nextChange else { continue }
            let changes = Set(budgets.map(\.categoryId)).compactMap { category in
                resolver.nextChange(of: category, after: month).map { (category.rawValue, $0.rawValue) }
            }
            #expect(Dictionary(uniqueKeysWithValues: changes) == nextChange, "\(month)")
        }
    }

    @Test(arguments: try VectorFile.load("budget-limits", as: File.self).ids)
    func matchesIDVector(_ vector: IDCase) throws {
        let month = try #require(MonthKey(rawValue: vector.monthKey))
        #expect(Budget(categoryId: .init(rawValue: vector.categoryId), month: month, limit: 1).id.rawValue == vector.expected)
    }
}
