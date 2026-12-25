import Foundation
import Testing
@testable import LedgerCore

struct MonthlyReportVectorTests {
    struct File: Decodable {
        let cases: [Case]
        let days: [DaysCase]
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

    struct DaysCase: Decodable, Sendable, CustomTestStringConvertible {
        struct Transaction: Decodable, Sendable {
            let kind: TransactionKind
            let instant: String
            let amount: Money
        }

        struct Expected: Decodable, Sendable {
            let dayCount: Int
            /// Only the days that are not 0.
            let expense: [String: Money]
            let income: [String: Money]
        }

        let name: String
        let year: Int
        let month: Int
        let timeZone: String
        let transactions: [Transaction]
        let expected: Expected

        var testDescription: String { name }
    }

    @Test func fileHasCases() throws {
        let file = try VectorFile.load("monthly-report", as: File.self)
        #expect(!file.cases.isEmpty)
        #expect(!file.days.isEmpty)
    }

    @Test(arguments: try VectorFile.load("monthly-report", as: File.self).cases)
    func matchesVector(_ vector: Case) throws {
        let report = MonthlyReport(
            transactions: vector.transactions.map(\.model), categories: vector.categories.map(\.model),
            month: try #require(MonthKey(year: 2026, month: 12)), calendar: Fixtures.calendar
        )

        #expect(report.summary == MonthSummary(income: vector.expected.income, expense: vector.expected.expense))
        #expect(report.summary.net == vector.expected.net)
        #expect(entries(report.entries(of: .expense)) == vector.expected.expenseEntries)
        #expect(entries(report.entries(of: .income)) == vector.expected.incomeEntries)
    }

    @Test(arguments: try VectorFile.load("monthly-report", as: File.self).days)
    func matchesDaysVector(_ vector: DaysCase) throws {
        // The app's own calendar, with only the time zone fixed.
        var calendar = Calendar.ledger
        calendar.timeZone = try #require(TimeZone(identifier: vector.timeZone))
        let transactions = try vector.transactions.map {
            Fixtures.transaction(amount: $0.amount, kind: $0.kind, date: try Date($0.instant, strategy: .iso8601))
        }
        let report = MonthlyReport(
            transactions: transactions, categories: [],
            month: try #require(MonthKey(year: vector.year, month: vector.month)), calendar: calendar
        )

        for (kind, expected, total) in [
            (TransactionKind.expense, vector.expected.expense, report.summary.expense),
            (.income, vector.expected.income, report.summary.income),
        ] {
            let days = report.days(of: kind)
            #expect(days.map(\.day) == Array(1...vector.expected.dayCount))
            let filled = days.filter { $0.total != .zero }.map { (String($0.day), $0.total) }
            #expect(Dictionary(uniqueKeysWithValues: filled) == expected)
            #expect(days.reduce(.zero) { $0 + $1.total } == total)
        }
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
