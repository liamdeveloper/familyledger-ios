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

    /// Removes the extra space between list sections, which is much larger on iOS 26 and later.
    func compactSections() -> some View {
        #if os(iOS)
        listSectionSpacing(0)
        #else
        self
        #endif
    }

    func hidingSystemTabBar() -> some View {
        #if os(iOS)
        toolbarVisibility(.hidden, for: .tabBar)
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

/// The navigation bar in the header color. Its dark color scheme gives the title and the status
/// bar light text.
struct HeaderNavigationBar: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        #if os(iOS)
        // Not `Theme.header`: inside the bar it would always resolve to its Dark Mode color.
        let color = Color(hex: colorScheme == .dark ? Theme.headerDark : Theme.headerLight)
        content
            .toolbarBackground(color, for: .navigationBar)
            .toolbarBackgroundVisibility(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
        #else
        content
        #endif
    }
}
