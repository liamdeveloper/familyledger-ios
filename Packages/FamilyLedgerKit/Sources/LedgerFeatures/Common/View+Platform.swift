import SwiftUI

/// iOS-only modifiers, wrapped so the package still compiles for macOS (its declared second platform).
extension View {
    /// Number pad for amounts. The pad has no minus key, so fields that accept negative
    /// amounts use the numbers-and-punctuation keyboard instead.
    func amountKeyboard(allowsNegative: Bool) -> some View {
        #if os(iOS)
        keyboardType(allowsNegative ? .numbersAndPunctuation : .numberPad)
        #else
        self
        #endif
    }

    func inlineNavigationTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }
}
