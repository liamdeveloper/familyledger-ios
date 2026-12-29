import Foundation
import Testing
@testable import LedgerCore

struct RecurringScheduleVectorTests {
    struct File: Decodable {
        let cases: [Case]
    }

    struct Case: Decodable, Sendable, CustomTestStringConvertible {
        struct Query: Decodable, Sendable {
            let from: String
            let expected: String?
        }

        let name: String
        let startDay: String
        let frequency: String
        let endDay: String?
        let occurrences: [String]
        let isComplete: Bool?
        let next: [Query]

        var testDescription: String { name }
    }

    @Test func fileCoversEveryFrequency() throws {
        let file = try VectorFile.load("recurring-schedule", as: File.self)
        #expect(Set(file.cases.map(\.frequency)) == Set(RecurrenceFrequency.allCases.map(\.rawValue)))
    }

    @Test(arguments: try VectorFile.load("recurring-schedule", as: File.self).cases)
    func matchesVector(_ vector: Case) throws {
        let schedule = RecurrenceSchedule(
            startDay: try #require(DayKey(rawValue: vector.startDay)),
            frequency: try #require(RecurrenceFrequency(rawValue: vector.frequency)),
            endDay: try vector.endDay.map { try #require(DayKey(rawValue: $0)) }
        )

        var occurrences: [String] = []
        var next = schedule.next(onOrAfter: schedule.startDay)
        while let day = next, occurrences.count < vector.occurrences.count {
            occurrences.append(day.rawValue)
            next = schedule.next(onOrAfter: day.adding(days: 1))
        }
        #expect(occurrences == vector.occurrences)
        if vector.isComplete == true { #expect(next == nil) }

        for query in vector.next {
            let from = try #require(DayKey(rawValue: query.from))
            #expect(schedule.next(onOrAfter: from)?.rawValue == query.expected, "from \(from)")
        }
    }
}

struct RecurringRuleTests {
    private func rule(last: String? = nil, end: String? = nil, isArchived: Bool = false) throws -> RecurringRule {
        RecurringRule(
            amount: 100, kind: .expense, walletId: Fixtures.cash, categoryId: Fixtures.food, frequency: .monthly,
            startDay: try day("2026-12-31"), endDay: try end.map(day), lastOccurrence: try last.map(day),
            isArchived: isArchived, createdBy: Fixtures.user
        )
    }

    private func day(_ rawValue: String) throws -> DayKey { try #require(DayKey(rawValue: rawValue)) }

    @Test func nextOccurrenceIsTodayUntilItIsRecorded() throws {
        let today = try day("2026-12-31")
        #expect(try rule().nextOccurrence(today: today) == today)
        #expect(try rule(last: "2026-12-31").nextOccurrence(today: today)?.rawValue == "2027-01-31")
    }

    /// Never a day in the past, even if nothing was recorded for months.
    @Test func nextOccurrenceIsNeverInThePast() throws {
        let today = try day("2027-02-15")
        #expect(try rule().nextOccurrence(today: today)?.rawValue == "2027-02-28")
        #expect(try rule(last: "2026-12-31").nextOccurrence(today: today)?.rawValue == "2027-02-28")
    }

    /// A clock that was set back must not show a day that is recorded already.
    @Test func nextOccurrenceIsAfterTheLastOneOnAnEarlierDay() throws {
        #expect(try rule(last: "2027-01-31").nextOccurrence(today: day("2027-01-02"))?.rawValue == "2027-02-28")
    }

    @Test func stoppedAndEndedRulesHaveNoNextOccurrence() throws {
        #expect(try rule(isArchived: true).nextOccurrence(today: day("2026-12-01")) == nil)
        #expect(try rule(end: "2027-01-30").nextOccurrence(today: day("2027-01-01")) == nil)
    }
}
