import Foundation
import LedgerCore

/// Converts between what the user types in an amount field and `Money`.
///
/// VND has no fractional part, so both `.` and `,` can only be grouping separators:
/// `"1.250.000"`, `"1,250,000"` and `"1 250 000"` all mean 1,250,000đ.
enum MoneyInput {
    private static let groupingSeparators: Set<Character> = [".", ",", " ", "\u{00A0}", "\u{202F}"]

    /// The largest amount accepted, positive or negative: 15 digits. Totals of thousands of such
    /// amounts still fit in `Int64`.
    static let maximum: Money = 999_999_999_999_999

    /// Returns `nil` for empty text, any character other than digits and grouping separators,
    /// a minus sign when `allowsNegative` is false, or a value above `maximum`.
    static func parse(_ text: String, allowsNegative: Bool) -> Money? {
        var digits = text.trimmingCharacters(in: .whitespaces)
        var isNegative = false
        if digits.first == "-" || digits.first == "\u{2212}" {
            guard allowsNegative else { return nil }
            isNegative = true
            digits.removeFirst()
        }
        digits.removeAll { groupingSeparators.contains($0) }
        guard !digits.isEmpty, digits.allSatisfy(\.isASCIIDigit),
              let value = Int64(digits), value <= maximum.minorUnits
        else { return nil }
        return Money(minorUnits: isNegative ? -value : value)
    }

    /// The text to put in the field when editing an existing amount: plain digits, no grouping,
    /// so it parses back to the same value.
    static func editingText(for money: Money) -> String {
        String(money.minorUnits)
    }
}

private extension Character {
    var isASCIIDigit: Bool { ("0"..."9").contains(self) }
}
