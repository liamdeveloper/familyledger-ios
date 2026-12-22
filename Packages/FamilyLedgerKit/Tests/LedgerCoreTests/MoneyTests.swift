import Foundation
import Testing
@testable import LedgerCore

struct MoneyTests {
    @Test func arithmetic() {
        let a: Money = 50_000
        let b: Money = 20_000
        #expect(a + b == 70_000)
        #expect(a - b == 30_000)
        #expect(-a == Money(minorUnits: -50_000))
        #expect(Money.zero == 0)
    }

    @Test func arithmeticStopsAtTheLimits() {
        let max = Money(minorUnits: .max)
        let min = Money(minorUnits: .min)
        #expect(max + 1 == max)
        #expect(min + -1 == min)
        #expect(min - 1 == min)
        #expect(max - -1 == max)
        #expect(-min == max)
        #expect(max + min == -1)
    }

    @Test func comparisonAndSign() {
        #expect(Money(minorUnits: 1) > .zero)
        #expect(Money(minorUnits: 1).isPositive)
        #expect(!Money.zero.isPositive)
        #expect(!Money(minorUnits: -1).isPositive)
    }

    @Test func codableAsBareInteger() throws {
        let data = try JSONEncoder().encode(Money(minorUnits: 1_250_000))
        #expect(String(decoding: data, as: UTF8.self) == "1250000")
        #expect(try JSONDecoder().decode(Money.self, from: data) == 1_250_000)
    }

    @Test(arguments: [
        (Int64(1_250_000), "₫1,250,000"),
        (-50_000, "-₫50,000"),
        (0, "₫0"),
    ])
    func formatsEnglish(minorUnits: Int64, expected: String) {
        #expect(Money(minorUnits: minorUnits).formatted(locale: Locale(identifier: "en_US")) == expected)
    }

    @Test(arguments: [
        (Int64(1_250_000), "1.250.000\u{00A0}₫"),
        (-50_000, "-50.000\u{00A0}₫"),
        (0, "0\u{00A0}₫"),
    ])
    func formatsVietnamese(minorUnits: Int64, expected: String) {
        #expect(Money(minorUnits: minorUnits).formatted(locale: Locale(identifier: "vi_VN")) == expected)
    }

    @Test func formatsLargestAmountWithoutRounding() {
        // Decimal keeps every digit; a Double would round above 2^53.
        let formatted = Money(minorUnits: .max).formatted(locale: Locale(identifier: "en_US"))
        #expect(formatted == "₫9,223,372,036,854,775,807")
    }
}
