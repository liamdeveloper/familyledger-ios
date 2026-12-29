/// The days on which a recurring transaction is due.
///
/// Every occurrence is counted from the start day, never from the one before. So 31 January is
/// followed by 28 February and then 31 March, not 28 March.
///
/// The Android app must find the same days: `recurring-schedule.json` is the specification.
public struct RecurrenceSchedule: Hashable, Sendable {
    public let startDay: DayKey
    public let frequency: RecurrenceFrequency
    /// Included.
    public let endDay: DayKey?

    public init(startDay: DayKey, frequency: RecurrenceFrequency, endDay: DayKey? = nil) {
        self.startDay = startDay
        self.frequency = frequency
        self.endDay = endDay
    }

    /// The first occurrence on `day` or later, or `nil` if there is none until the end day.
    public func next(onOrAfter day: DayKey) -> DayKey? {
        let next = switch frequency {
        case .daily: max(startDay, day)
        case .weekly: next(everyDays: 7, onOrAfter: day)
        case .monthly: next(everyMonths: 1, onOrAfter: day)
        case .yearly: next(everyMonths: 12, onOrAfter: day)
        }
        if let endDay, next > endDay { return nil }
        return next
    }

    private func next(everyDays interval: Int, onOrAfter day: DayKey) -> DayKey {
        guard day > startDay else { return startDay }
        let periods = (startDay.days(until: day) + interval - 1) / interval
        return startDay.adding(days: periods * interval)
    }

    private func next(everyMonths interval: Int, onOrAfter day: DayKey) -> DayKey {
        guard day > startDay else { return startDay }
        let months = (day.month.year - startDay.month.year) * 12 + day.month.month - startDay.month.month
        // The last occurrence that is not in a later month than `day`. It can still be before `day`.
        let periods = months / interval
        let candidate = startDay.adding(months: periods * interval)
        return candidate >= day ? candidate : startDay.adding(months: (periods + 1) * interval)
    }
}
