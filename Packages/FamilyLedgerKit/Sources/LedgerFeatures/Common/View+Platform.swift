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

    /// Light status bar text on iOS 27 and later, for screens that all have the header behind it.
    /// Not needed before: iOS 26 takes the color from `HeaderNavigationBar`, iOS 18 guesses it right.
    func lightStatusBar() -> some View {
        #if os(iOS)
        modifier(LightStatusBar())
        #else
        self
        #endif
    }
}

#if os(iOS)
/// On iOS 27 SwiftUI often leaves the status bar on automatic although the navigation bar is dark.
/// iOS then guesses the color, and after a change of tab the text can stay black on the header.
/// SwiftUI takes the style from the frontmost view controller, so an empty one in front decides it.
private struct LightStatusBar: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 27, *) {
            content.overlay { Style().frame(width: 0, height: 0) }
        } else {
            content
        }
    }

    private struct Style: UIViewControllerRepresentable {
        func makeUIViewController(context: Context) -> Controller { Controller() }
        func updateUIViewController(_ controller: Controller, context: Context) {}
    }

    private final class Controller: UIViewController {
        override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    }
}
#endif

/// The navigation bar in the header color. Its dark color scheme gives the title light text. The
/// status bar needs `lightStatusBar` too.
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
