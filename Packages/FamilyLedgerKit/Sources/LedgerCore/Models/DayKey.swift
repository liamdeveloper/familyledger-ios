import Foundation

/// A calendar day without a time or a time zone, for what is due on a day rather than at a moment.
public struct DayKey: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let month: MonthKey
    /// 1...31, and always a day that `month` has.
    public let day: Int

    /// Returns `nil` if `month` has no such day.
    public init?(month: MonthKey, day: Int) {
        guard day >= 1, day <= month.dayCount(in: Self.arithmetic) else { return nil }
        self.month = month
        self.day = day
    }

    public init(date: Date, calendar: Calendar) {
        month = MonthKey(date: date, calendar: calendar)
        day = calendar.component(.day, from: date)
    }

    /// Reads the stored form. Returns `nil` unless `rawValue` is exactly `yyyy-MM-dd` in the digits
    /// 0–9, and a day that exists.
    public init?(rawValue: String) {
        guard rawValue.wholeMatch(of: /[0-9]{4}-[0-9]{2}-[0-9]{2}/) != nil,
              let month = MonthKey(rawValue: String(rawValue.prefix(7))), let day = Int(rawValue.suffix(2))
        else { return nil }
        self.init(month: month, day: day)
    }

    private init(validMonth month: MonthKey, day: Int) {
        self.month = month
        self.day = day
    }

    /// `"2026-12-21"`, the form stored in Firestore. Sorts like the days themselves.
    public var rawValue: String { month.rawValue + String(format: "-%02d", day) }

    public var description: String { rawValue }

    /// Noon, so a small difference between time zones stays on the same day.
    public func noon(in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: month.year, month: month.month, day: day, hour: 12)) ?? .distantPast
    }

    public static func < (lhs: DayKey, rhs: DayKey) -> Bool {
        (lhs.month, lhs.day) < (rhs.month, rhs.day)
    }

    // MARK: Arithmetic

    /// Without daylight saving time every day has 24 hours, so the device's time zone plays no part.
    private static let arithmetic: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    private static let secondsPerDay = 86_400

    public func adding(days: Int) -> DayKey {
        let date = noon(in: Self.arithmetic).addingTimeInterval(TimeInterval(days * Self.secondsPerDay))
        return DayKey(date: date, calendar: Self.arithmetic)
    }

    /// Negative if `other` is earlier.
    public func days(until other: DayKey) -> Int {
        let seconds = other.noon(in: Self.arithmetic).timeIntervalSince(noon(in: Self.arithmetic))
        return Int(seconds) / Self.secondsPerDay
    }

    /// The same day `months` later, or the last day of that month if it is shorter.
    public func adding(months: Int) -> DayKey {
        let index = month.year * 12 + month.month - 1 + months
        guard let target = MonthKey(year: index / 12, month: index % 12 + 1) else { return self }
        return DayKey(validMonth: target, day: min(day, target.dayCount(in: Self.arithmetic)))
    }
}
