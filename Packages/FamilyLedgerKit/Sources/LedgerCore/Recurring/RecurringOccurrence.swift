import Foundation

/// One day of a recurring rule, recorded as a transaction.
public struct RecurringOccurrence: Hashable, Sendable {
    public let ruleId: RecurringRule.ID
    public let day: DayKey

    public init(ruleId: RecurringRule.ID, day: DayKey) {
        self.ruleId = ruleId
        self.day = day
    }

    /// The same on every device, so two devices that record the same day write the same document.
    /// Part of the stored data: one different character would record the day twice.
    public var transactionId: LedgerTransaction.ID { .init(rawValue: "\(ruleId.rawValue)_\(day.rawValue)") }
}

extension RecurringRule {
    /// The days up to `today` that are not recorded yet, oldest first.
    ///
    /// Not `isOver`: a rule whose last day has passed can still have a day that was missed while the
    /// app was closed. Only stopping drops such days.
    /// - Parameter recorded: The newest day this device has recorded, if `lastOccurrence` may be older.
    public func dueOccurrences(until today: DayKey, recorded: DayKey? = nil) -> [DayKey] {
        guard !isArchived else { return [] }
        var days: [DayKey] = []
        var firstOpenDay = [lastOccurrence, recorded].compactMap(\.self).max()?.adding(days: 1) ?? startDay
        while let day = schedule.next(onOrAfter: firstOpenDay), day <= today {
            days.append(day)
            firstOpenDay = day.adding(days: 1)
        }
        return days
    }

    /// What to record for `day`, with the amount, wallet and category the rule has now.
    /// - Parameter date: When it is recorded. The transaction itself is dated noon of `day`.
    public func transaction(on day: DayKey, createdBy user: UserID, at date: Date, calendar: Calendar) -> LedgerTransaction {
        let occurrence = RecurringOccurrence(ruleId: id, day: day)
        return LedgerTransaction(
            id: occurrence.transactionId, amount: amount, kind: kind, walletId: walletId, categoryId: categoryId,
            date: day.noon(in: calendar), note: note, occurrence: occurrence,
            createdBy: user, createdAt: date, updatedAt: date
        )
    }
}
