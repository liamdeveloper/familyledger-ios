import Foundation
import Testing
@testable import LedgerCore

struct RecurringTransactionsVectorTests {
    struct File: Decodable {
        let cases: [Case]
    }

    struct Case: Decodable, Sendable, CustomTestStringConvertible {
        struct Rule: Decodable, Sendable {
            let id: String
            let startDay: String
            let frequency: String
            let endDay: String?
            let lastOccurrence: String?
            let isArchived: Bool?
        }

        struct Expected: Decodable, Equatable, Sendable {
            let id: String
            let occurrenceDay: String
            let date: String
            let monthKey: String
        }

        let name: String
        let rule: Rule
        let today: String
        let timeZone: String
        let expected: [Expected]

        var testDescription: String { name }
    }

    @Test(arguments: try VectorFile.load("recurring-transactions", as: File.self).cases)
    func matchesVector(_ vector: Case) throws {
        var calendar = Calendar.ledger
        calendar.timeZone = try #require(TimeZone(identifier: vector.timeZone))
        let rule = RecurringRule(
            id: .init(rawValue: vector.rule.id), amount: 5_000, kind: .income, walletId: Fixtures.bank,
            categoryId: Fixtures.food, note: "Flat", frequency: try #require(RecurrenceFrequency(rawValue: vector.rule.frequency)),
            startDay: try day(vector.rule.startDay), endDay: try vector.rule.endDay.map(day),
            lastOccurrence: try vector.rule.lastOccurrence.map(day), isArchived: vector.rule.isArchived ?? false,
            createdBy: Fixtures.user
        )
        let now = Fixtures.date(2027, 6, 1)
        let transactions = rule.dueOccurrences(until: try day(vector.today)).map {
            rule.transaction(on: $0, createdBy: UserID(rawValue: "someone"), at: now, calendar: calendar)
        }

        #expect(transactions.map {
            Case.Expected(
                id: $0.id.rawValue, occurrenceDay: $0.occurrence?.day.rawValue ?? "", date: $0.date.formatted(.iso8601),
                monthKey: MonthKey(date: $0.date, calendar: calendar).rawValue
            )
        } == vector.expected)
        for transaction in transactions {
            #expect(transaction.amount == rule.amount)
            #expect(transaction.kind == rule.kind)
            #expect(transaction.walletId == rule.walletId)
            #expect(transaction.categoryId == rule.categoryId)
            #expect(transaction.note == rule.note)
            #expect(transaction.occurrence?.ruleId == rule.id)
            #expect(transaction.createdBy.rawValue == "someone")
            #expect(transaction.createdAt == now)
        }
    }

    /// The rules this device read can be older than what it has recorded since.
    @Test func daysRecordedHereAreNotDueAgain() throws {
        let rule = RecurringRule(
            amount: 100, kind: .expense, walletId: Fixtures.cash, categoryId: Fixtures.food, frequency: .daily,
            startDay: try day("2026-12-28"), lastOccurrence: try day("2026-12-29"), createdBy: Fixtures.user
        )
        let today = try day("2026-12-31")
        #expect(rule.dueOccurrences(until: today, recorded: try day("2026-12-30")) == [today])
        #expect(rule.dueOccurrences(until: today, recorded: try day("2026-12-28")).count == 2)
        #expect(rule.dueOccurrences(until: today, recorded: today).isEmpty)
    }

    private func day(_ rawValue: String) throws -> DayKey { try #require(DayKey(rawValue: rawValue)) }
}
