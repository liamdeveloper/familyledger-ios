/// How much of an amount has been spent: of a budget's limit, or of a month's income.
///
/// The Android app must compute the same numbers: `budget-progress.json` is the specification.
public struct SpendingProgress: Equatable, Sendable {
    public enum Level: String, Codable, Equatable, Sendable {
        case normal
        /// At least 80% is spent.
        case warning
        /// Nothing is left, or more was spent than there was.
        case exceeded
    }

    public let spent: Money
    /// Always positive.
    public let limit: Money
    /// Whole percent, rounded down, so 80 and 100 are reached only when that much is really spent.
    public let percent: Int64
    public let level: Level

    /// Negative when more was spent than there was.
    public var left: Money { limit - spent }

    /// `nil` without a positive limit: there is nothing to compare the spending with.
    public init?(spent: Money, of limit: Money) {
        guard limit.isPositive else { return nil }
        self.spent = spent
        self.limit = limit
        // 128 bits: a hundred times an amount close to the limit of `Int64` does not fit in 64.
        percent = Int64(clamping: Int128(spent.minorUnits) * 100 / Int128(limit.minorUnits))
        level = switch percent {
        case ..<80: .normal
        case ..<100: .warning
        default: .exceeded
        }
    }
}
