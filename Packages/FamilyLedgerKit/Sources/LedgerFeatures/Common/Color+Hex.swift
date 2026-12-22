import SwiftUI

extension Color {
    /// A color that follows Light and Dark Mode.
    init(light: String, dark: String) {
        #if os(iOS)
        self.init(uiColor: UIColor { traits in
            UIColor(Color(hex: traits.userInterfaceStyle == .dark ? dark : light))
        })
        #else
        self.init(nsColor: NSColor(name: nil) { appearance in
            NSColor(Color(hex: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light))
        })
        #endif
    }

    /// A color from the `#RRGGBB` strings stored on categories. Invalid strings give gray,
    /// so a bad value in the database never breaks a screen.
    init(hex: String) {
        guard let rgb = Self.rgb(fromHex: hex) else {
            self = .gray
            return
        }
        self.init(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }

    /// Red, green and blue in 0...1, or `nil` unless `hex` is `#` followed by six hex digits.
    static func rgb(fromHex hex: String) -> (red: Double, green: Double, blue: Double)? {
        guard hex.count == 7, hex.first == "#",
              hex.dropFirst().allSatisfy(\.isHexDigit),
              let value = UInt32(hex.dropFirst(), radix: 16)
        else { return nil }
        return (
            Double((value >> 16) & 0xFF) / 255,
            Double((value >> 8) & 0xFF) / 255,
            Double(value & 0xFF) / 255
        )
    }
}
