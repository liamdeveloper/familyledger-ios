import Foundation
import Testing
@testable import LedgerCore

struct MonthlyReportVectorTests {
    struct File: Decodable {
        let cases: [Case]
    }

    struct Case: Decodable, Sendable, CustomTestStringConvertible {
        struct Transaction: Decodable, Sendable {
            let kind: TransactionKind
            let categoryId: String
            let amount: Money

            var model: LedgerTransaction {
                LedgerTransaction(
                    amount: amount, kind: kind, walletId: Fixtures.cash, categoryId: .init(rawValue: categoryId),
                    date: Fixtures.date(2026, 12, 14), createdBy: Fixtures.user
                )
            }
        }

        struct Child: Decodable, Sendable, Equatable {
            let id: String
            let total: Money
        }

        struct Entry: Decodable, Sendable, Equatable {
            let id: String?
            let total: Money
            let direct: Money
            let percent: Int
            let children: [Child]
        }

        struct Expected: Decodable, Sendable {
            let income: Money
            let expense: Money
            let net: Money
            let expenseEntries: [Entry]
            let incomeEntries: [Entry]
        }

        let name: String
        let categories: [CategoryTreeVectorTests.Case.Stored]
        let transactions: [Transaction]
        let expected: Expected

        var testDescription: String { name }
    }

    @Test func fileHasCases() throws {
        #expect(try !VectorFile.load("monthly-report", as: File.self).cases.isEmpty)
    }

    @Test(arguments: try VectorFile.load("monthly-report", as: File.self).cases)
    func matchesVector(_ vector: Case) {
        let report = MonthlyReport(
            transactions: vector.transactions.map(\.model), categories: vector.categories.map(\.model)
        )

        #expect(report.summary == MonthSummary(income: vector.expected.income, expense: vector.expected.expense))
        #expect(report.summary.net == vector.expected.net)
        #expect(entries(report.entries(of: .expense)) == vector.expected.expenseEntries)
        #expect(entries(report.entries(of: .income)) == vector.expected.incomeEntries)
    }

    private func entries(_ entries: [MonthlyReport.Entry]) -> [Case.Entry] {
        entries.map { entry in
            Case.Entry(
                id: entry.id?.rawValue, total: entry.total, direct: entry.direct, percent: entry.percent,
                children: entry.children.map { Case.Child(id: $0.id.rawValue, total: $0.total) }
            )
        }
    }
}
