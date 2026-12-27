import LedgerCore

/// What a `.task(id:)` that loads a month depends on: it starts again when either value changes.
struct MonthLoad: Hashable {
    var month: MonthKey
    /// Goes up to load the same month again after a failure.
    var attempt = 0
}
