import Foundation
import LedgerCore

/// The month a tab shows. Every tab has its own.
struct MonthSelection: Equatable {
    private(set) var month: MonthKey
    /// The current month when the app was last opened or came back, see `followCurrent(now:calendar:)`.
    private var current: MonthKey

    init(now: Date, calendar: Calendar) {
        current = MonthKey(date: now, calendar: calendar)
        month = current
    }

    mutating func showPrevious() { month = month.previous }
    mutating func showNext() { month = month.next }
    mutating func show(_ month: MonthKey) { self.month = month }

    /// Moves on to the new month if one has begun while the current month was on screen.
    /// A month the user chose stays.
    mutating func followCurrent(now: Date, calendar: Calendar) {
        let new = MonthKey(date: now, calendar: calendar)
        if month == current { month = new }
        current = new
    }
}
