import Foundation
import Testing
@testable import LedgerCore

struct MonthKeyTests {
    @Test func rawValueIsZeroPadded() throws {
        #expect(try #require(MonthKey(year: 2026, month: 3)).rawValue == "2026-03")
        #expect(try #require(MonthKey(year: 2026, month: 12)).rawValue == "2026-12")
    }

    @Test func rejectsInvalidMonth() {
        #expect(MonthKey(year: 2026, month: 0) == nil)
        #expect(MonthKey(year: 2026, month: 13) == nil)
    }

    @Test func readsOnlyTheStoredForm() {
        #expect(MonthKey(rawValue: "2026-12") == MonthKey(year: 2026, month: 12))
        #expect(MonthKey(rawValue: "2027-01")?.rawValue == "2027-01")
        for invalid in ["2026-13", "2026-00", "2026-1", "26-12", "2026/12", "2026-12-01", " 2026-12", "2026-12\n", "+026-12", "٢٠٢٦-١٢", ""] {
            #expect(MonthKey(rawValue: invalid) == nil, "\(invalid)")
        }
    }

    @Test func fromDateUsesCalendarTimeZone() {
        // 31 Dec 2026, 20:00 UTC is already 1 Jan 2027 in Vietnam (UTC+7).
        let date = Date(timeIntervalSince1970: 1_798_747_200)
        #expect(MonthKey(date: date, calendar: Fixtures.calendar).rawValue == "2027-01")
    }

    @Test func nextAndPreviousCrossYears() throws {
        let december = try #require(MonthKey(year: 2026, month: 12))
        #expect(december.next.rawValue == "2027-01")
        #expect(december.next.previous == december)
        #expect(try #require(MonthKey(year: 2027, month: 1)).previous.rawValue == "2026-12")
    }

    @Test func ordering() throws {
        let a = try #require(MonthKey(year: 2026, month: 12))
        let b = try #require(MonthKey(year: 2027, month: 1))
        #expect(a < b)
    }
}

struct LedgerCalendarTests {
    @Test func isGregorianWhateverTheDeviceUses() {
        #expect(Calendar.ledger.identifier == .gregorian)
    }
}
