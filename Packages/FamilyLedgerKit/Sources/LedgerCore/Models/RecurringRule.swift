import Foundation

/// How often a recurring transaction is due. The day of the week, of the month or of the year
/// comes from the start day.
public enum RecurrenceFrequency: String, Hashable, Sendable, CaseIterable {
    case daily
    case weekly
    case monthly
    case yearly
}

/// A transaction that repeats, such as rent or a salary. `RecurrenceSchedule` finds its days.
public struct RecurringRule: Identifiable, Hashable, Sendable {
    public typealias ID = Identifier<RecurringRule>

    public let id: ID
    /// Always positive; the direction comes from `kind`.
    public var amount: Money
    public var kind: TransactionKind
    public var walletId: Wallet.ID
    public var categoryId: Category.ID
    public var note: String
    /// Together with `startDay` it decides every occurrence, so neither changes after the first one.
    public var frequency: RecurrenceFrequency
    /// The first occurrence.
    public var startDay: DayKey
    /// The last day an occurrence can be on, or `nil` to go on until the rule is stopped.
    public var endDay: DayKey?
    /// The newest occurrence that was recorded as a transaction. Not edited by the user: only
    /// recording an occurrence moves it.
    public internal(set) var lastOccurrence: DayKey?
    /// Stopped for good: continuing would record everything that was due in between.
    public var isArchived: Bool
    public let createdBy: UserID
    public let createdAt: Date
    public var updatedAt: Date

    public init(
        id: ID = .random(),
        amount: Money,
        kind: TransactionKind,
        walletId: Wallet.ID,
        categoryId: Category.ID,
        note: String = "",
        frequency: RecurrenceFrequency,
        startDay: DayKey,
        endDay: DayKey? = nil,
        lastOccurrence: DayKey? = nil,
        isArchived: Bool = false,
        createdBy: UserID,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.amount = amount
        self.kind = kind
        self.walletId = walletId
        self.categoryId = categoryId
        self.note = note
        self.frequency = frequency
        self.startDay = startDay
        self.endDay = endDay
        self.lastOccurrence = lastOccurrence
        self.isArchived = isArchived
        self.createdBy = createdBy
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

extension RecurringRule {
    public var schedule: RecurrenceSchedule {
        RecurrenceSchedule(startDay: startDay, frequency: frequency, endDay: endDay)
    }

    /// The next day it is due, today included, that is not recorded yet. `nil` once it has stopped
    /// or ended.
    public func nextOccurrence(today: DayKey) -> DayKey? {
        guard !isArchived else { return nil }
        let firstOpenDay = lastOccurrence.map { max($0.adding(days: 1), today) } ?? today
        return schedule.next(onOrAfter: firstOpenDay)
    }

    /// Stopped, or its last day has passed. Such a rule cannot be changed any more: going on would
    /// record everything that was due in between.
    public func isOver(today: DayKey) -> Bool {
        isArchived || endDay.map { $0 < today } == true
    }

    /// The frequency and the start day cannot change once the first occurrence was recorded or its
    /// day has passed: others would make days due that lie in the past.
    public func isScheduleLocked(today: DayKey) -> Bool {
        lastOccurrence != nil || startDay < today
    }
}
