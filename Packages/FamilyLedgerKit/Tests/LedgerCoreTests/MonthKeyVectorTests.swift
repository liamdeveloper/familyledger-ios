import Foundation
import Testing
@testable import LedgerCore

struct MonthKeyVectorTests {
    struct File: Decodable {
        let fromInstant: [InstantCase]
        let neighbors: [NeighborCase]
    }

    struct InstantCase: Decodable, Sendable, CustomTestStringConvertible {
        let name: String
        let instant: String
        let timeZone: String
        let expected: String

        var testDescription: String { name }
    }

    struct NeighborCase: Decodable, Sendable, CustomTestStringConvertible {
        let year: Int
        let month: Int
        let key: String
        let previous: String
        let next: String

        var testDescription: String { key }
    }

    @Test func fileHasCases() throws {
        let file = try VectorFile.load("month-key", as: File.self)
        #expect(!file.fromInstant.isEmpty)
        #expect(!file.neighbors.isEmpty)
    }

    @Test(arguments: try VectorFile.load("month-key", as: File.self).fromInstant)
    func matchesInstantVector(_ vector: InstantCase) throws {
        let date = try Date(vector.instant, strategy: .iso8601)
        // The app's own calendar, with only the time zone fixed.
        var calendar = Calendar.ledger
        calendar.timeZone = try #require(TimeZone(identifier: vector.timeZone))
        #expect(MonthKey(date: date, calendar: calendar).rawValue == vector.expected)
    }

    @Test(arguments: try VectorFile.load("month-key", as: File.self).neighbors)
    func matchesNeighborVector(_ vector: NeighborCase) throws {
        let key = try #require(MonthKey(year: vector.year, month: vector.month))
        #expect(key.rawValue == vector.key)
        #expect(key.previous.rawValue == vector.previous)
        #expect(key.next.rawValue == vector.next)
    }
}
