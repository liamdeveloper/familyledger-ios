import Foundation

/// An amount of money in the currency's smallest unit (VND: 1 = 1đ).
///
/// Wraps `Int64` so amounts cannot be mixed with counts or other integers, and so
/// money never passes through floating point. Stored in Firestore as a plain integer.
public struct Money: Hashable, Comparable, Sendable {
    public var minorUnits: Int64

    public init(minorUnits: Int64) {
        self.minorUnits = minorUnits
    }

    public var isPositive: Bool { minorUnits > 0 }

    public static func < (lhs: Money, rhs: Money) -> Bool {
        lhs.minorUnits < rhs.minorUnits
    }

    public static prefix func - (operand: Money) -> Money {
        .zero - operand
    }
}

/// Addition and subtraction stop at the `Int64` limits instead of trapping, so a stored amount
/// that is far too large shows a wrong total rather than crashing the app on every launch.
/// `MoneyInput.maximum` keeps typed amounts far below those limits.
extension Money: AdditiveArithmetic {
    public static let zero = Money(minorUnits: 0)

    public static func + (lhs: Money, rhs: Money) -> Money {
        let (sum, overflow) = lhs.minorUnits.addingReportingOverflow(rhs.minorUnits)
        return Money(minorUnits: overflow ? (rhs.minorUnits > 0 ? .max : .min) : sum)
    }

    public static func - (lhs: Money, rhs: Money) -> Money {
        let (difference, overflow) = lhs.minorUnits.subtractingReportingOverflow(rhs.minorUnits)
        return Money(minorUnits: overflow ? (rhs.minorUnits > 0 ? .min : .max) : difference)
    }
}

extension Money: ExpressibleByIntegerLiteral {
    public init(integerLiteral value: Int64) {
        self.init(minorUnits: value)
    }
}

extension Money: Codable {
    /// Encodes as a bare integer, not as `{"minorUnits": …}`.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.init(minorUnits: try container.decode(Int64.self))
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(minorUnits)
    }
}

extension Money {
    /// Formats the amount as Vietnamese đồng, e.g. `₫1,250,000` (en_US) or `1.250.000 ₫` (vi_VN).
    ///
    /// The app supports a single currency in version 1. Call this from the UI layer only;
    /// never store formatted strings.
    public func formatted(locale: Locale = .current) -> String {
        Decimal(minorUnits).formatted(.currency(code: "VND").locale(locale))
    }
}
