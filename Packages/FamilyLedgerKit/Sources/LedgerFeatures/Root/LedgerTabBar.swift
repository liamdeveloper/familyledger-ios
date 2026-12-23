import SwiftUI

/// The app's tab bar: a floating capsule with the selected tab in white.
struct LedgerTabBar: View {
    @Binding var selection: AppTab

    /// The space screens leave free at the bottom, see `tabBarSpace()`.
    static let height: CGFloat = 70

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                let isSelected = tab == selection
                Button {
                    selection = tab
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.systemImage)
                            .font(.system(size: 18, weight: .medium))
                            .frame(height: 22)
                        Text(verbatim: tab.title)
                            .font(.caption2.weight(isSelected ? .semibold : .regular))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(isSelected ? Theme.onLight : Theme.onHeader)
                    .frame(maxWidth: .infinity)
                    .frame(height: 58)
                    .background(Capsule().fill(isSelected ? Color.white : .clear))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityShowsLargeContentViewer {
                    Label {
                        Text(verbatim: tab.title)
                    } icon: {
                        Image(systemName: tab.systemImage)
                    }
                }
            }
        }
        .padding(4)
        .background(Capsule().fill(Theme.tabBar))
        // Like the system bar: its labels hardly grow, and at accessibility sizes a long press
        // shows them large instead. With a larger limit "Transactions" is cut off next to four
        // other tabs.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }
}

extension View {
    /// Keeps the end of a tab's content above the tab bar. Every screen inside a tab applies it
    /// itself: an inset set outside a `TabView` does not reach the views in it.
    func tabBarSpace() -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            Color.clear.frame(height: LedgerTabBar.height)
        }
    }
}
