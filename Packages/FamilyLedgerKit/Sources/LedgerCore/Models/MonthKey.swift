import Foundation

/// A calendar month, used to query transactions with a single equality filter.
public struct MonthKey: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let year: Int
    /// 1...12
    public let month: Int

    /// Returns `nil` if `month` is outside 1...12.
    public init?(year: Int, month: Int) {
        guard (1...12).contains(month) else { return nil }
        self.year = year
        self.month = month
    }

    public init(date: Date, calendar: Calendar) {
        let components = calendar.dateComponents([.year, .month], from: date)
        // A Gregorian-style calendar always returns both components for a valid date.
        self.year = components.year ?? 1970
        self.month = components.month ?? 1
    }

    /// Reads the stored form. Returns `nil` unless `rawValue` is exactly `yyyy-MM` in the digits 0–9.
    public init?(rawValue: String) {
        guard rawValue.wholeMatch(of: /[0-9]{4}-[0-9]{2}/) != nil,
              let year = Int(rawValue.prefix(4)), let month = Int(rawValue.suffix(2))
        else { return nil }
        self.init(year: year, month: month)
    }

    private init(validYear year: Int, month: Int) {
        self.year = year
        self.month = month
    }

    /// `"2026-12"`, the value stored in Firestore's `monthKey` field.
    public var rawValue: String {
        String(format: "%04d-%02d", year, month)
    }

    public var description: String { rawValue }

    public var next: MonthKey {
        month == 12 ? MonthKey(validYear: year + 1, month: 1) : MonthKey(validYear: year, month: month + 1)
    }

    public var previous: MonthKey {
        month == 1 ? MonthKey(validYear: year - 1, month: 12) : MonthKey(validYear: year, month: month - 1)
    }

    /// Noon on the first day of the month.
    public func firstDay(in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: 1, hour: 12)) ?? .distantPast
    }

    /// 28...31
    public func dayCount(in calendar: Calendar) -> Int {
        // A Gregorian calendar always knows the days of a month.
        calendar.range(of: .day, in: .month, for: firstDay(in: calendar))?.count ?? 31
    }

    public static func < (lhs: MonthKey, rhs: MonthKey) -> Bool {
        (lhs.year, lhs.month) < (rhs.year, rhs.month)
    }
}

extension Calendar {
    /// The calendar that decides which month a transaction belongs to. Always Gregorian:
    /// `Calendar.current` follows the device settings, and a Buddhist calendar would store the
    /// year 2026 as 2569.
    public static var ledger: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        return calendar
    }
}
