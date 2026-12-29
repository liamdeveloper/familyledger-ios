import Foundation
import Testing
@testable import LedgerCore

struct DayKeyTests {
    struct File: Decodable {
        let fromInstant: [InstantCase]
        let invalid: [String]
    }

    struct InstantCase: Decodable, Sendable, CustomTestStringConvertible {
        let name: String
        let instant: String
        let timeZone: String
        let expected: String

        var testDescription: String { name }
    }

    private func day(_ rawValue: String) throws -> DayKey { try #require(DayKey(rawValue: rawValue)) }

    @Test func fileHasCases() throws {
        let file = try VectorFile.load("day-key", as: File.self)
        #expect(!file.fromInstant.isEmpty)
        #expect(!file.invalid.isEmpty)
    }

    @Test(arguments: try VectorFile.load("day-key", as: File.self).fromInstant)
    func matchesInstantVector(_ vector: InstantCase) throws {
        let date = try Date(vector.instant, strategy: .iso8601)
        // The app's own calendar, with only the time zone fixed.
        var calendar = Calendar.ledger
        calendar.timeZone = try #require(TimeZone(identifier: vector.timeZone))
        let day = DayKey(date: date, calendar: calendar)
        #expect(day.rawValue == vector.expected)
        #expect(DayKey(rawValue: vector.expected) == day)
        // What the date picker of a form shows and gives back.
        #expect(DayKey(date: day.noon(in: calendar), calendar: calendar) == day)
    }

    @Test(arguments: try VectorFile.load("day-key", as: File.self).invalid)
    func rejectsInvalidVector(_ rawValue: String) {
        #expect(DayKey(rawValue: rawValue) == nil)
    }

    @Test func sortsLikeItsStoredForm() throws {
        let days = ["2027-01-01", "2026-02-28", "2026-12-31", "2026-02-03"]
        #expect(try days.map(day).sorted().map(\.rawValue) == days.sorted())
    }

    @Test func countsDaysOverAYear() throws {
        let start = try day("2027-12-30")
        #expect(start.adding(days: 3).rawValue == "2028-01-02")
        #expect(start.adding(days: 366).rawValue == "2028-12-30")
        #expect(start.adding(days: -364).rawValue == "2026-12-31")
        #expect(start.days(until: try day("2028-12-30")) == 366)
        #expect(start.days(until: try day("2027-12-01")) == -29)
    }

    @Test func countsMonthsOverAYear() throws {
        let start = try day("2026-12-31")
        #expect(start.adding(months: 2).rawValue == "2027-02-28")
        #expect(start.adding(months: 12).rawValue == "2027-12-31")
        #expect(start.adding(months: 0) == start)
    }
}
