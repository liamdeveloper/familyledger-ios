import LedgerCore
import Testing
@testable import LedgerFeatures

struct MoneyInputTests {
    @Test(arguments: [
        ("1250000", 1_250_000),
        ("1.250.000", 1_250_000),
        ("1,250,000", 1_250_000),
        ("1 250 000", 1_250_000),
        ("1\u{00A0}250\u{00A0}000", 1_250_000),
        ("  42  ", 42),
        ("0", 0),
        ("999.999.999.999.999", 999_999_999_999_999),
    ] as [(String, Int64)])
    func parsesGroupedDigits(text: String, expected: Int64) {
        #expect(MoneyInput.parse(text, allowsNegative: false) == Money(minorUnits: expected))
    }

    @Test(arguments: ["", "   ", "abc", "12a", "1.5e3", "--5", "+5", "1000000000000000", "-1000000000000000", "9223372036854775808", "-"])
    func rejectsInvalidText(text: String) {
        #expect(MoneyInput.parse(text, allowsNegative: true) == nil)
    }

    @Test func minusNeedsPermission() {
        #expect(MoneyInput.parse("-200.000", allowsNegative: true) == -200_000)
        #expect(MoneyInput.parse("\u{2212}200", allowsNegative: true) == -200)
        #expect(MoneyInput.parse("-200.000", allowsNegative: false) == nil)
    }

    @Test(arguments: [0, 1_250_000, -200_000] as [Int64])
    func editingTextParsesBack(value: Int64) {
        let money = Money(minorUnits: value)
        #expect(MoneyInput.parse(MoneyInput.editingText(for: money), allowsNegative: true) == money)
    }
}
