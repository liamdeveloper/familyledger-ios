import LedgerCore
import SwiftUI

/// The app's tab bar: a floating capsule with the selected tab in white.
struct LedgerTabBar: View {
    @Binding var selection: AppTab
    /// Read only here, so a new number redraws this bar and not the tabs.
    let currentBudgets: CurrentBudgetsModel

    /// The space screens leave free at the bottom, see `tabBarSpace()`.
    static let height: CGFloat = 70

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                let isSelected = tab == selection
                let badge = badge(of: tab)
                Button {
                    selection = tab
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.systemImage)
                            .font(.system(size: 18, weight: .medium))
                            .frame(height: 22)
                            // From the leading edge, so a wider number grows away from the icon.
                            .overlay(alignment: .topLeading) {
                                if badge > 0 { TabBadge(count: badge).offset(x: 15, y: -5) }
                            }
                        Text(verbatim: tab.title)
                            .font(.caption2.weight(isSelected ? .semibold : .regular))
                            .lineLimit(1)
                            // "Transactions" is the longest. It needs this with Display Zoom, where
                            // the screen is 320 points wide.
                            .minimumScaleFactor(0.65)
                            // Keeps it inside the round ends of the white capsule.
                            .padding(.horizontal, 4)
                    }
                    .foregroundStyle(isSelected ? Theme.onLight : Theme.onHeader)
                    .frame(maxWidth: .infinity)
                    .frame(height: 58)
                    .background(Capsule().fill(isSelected ? Color.white : .clear))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityValue(badge > 0 ? Text("\(badge) budgets at or over the limit", bundle: .module) : Text(verbatim: ""))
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
        // Like the system bar: its labels do not grow, and at accessibility sizes a long press
        // shows them large instead. Next to four other tabs "Transactions" has no room to grow, and
        // it would look much smaller than the other labels.
        .dynamicTypeSize(...DynamicTypeSize.large)
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }

    /// 0 for no badge.
    private func badge(of tab: AppTab) -> Int {
        tab == .budgets ? currentBudgets.exceededCount : 0
    }
}

/// The number beside the top right corner of a tab's icon.
private struct TabBadge: View {
    let count: Int

    var body: some View {
        Text(verbatim: "\(count)")
            .font(.system(size: 12, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(Theme.onLight)
            .fixedSize()
            .padding(.horizontal, 5)
            .frame(minWidth: 18, minHeight: 18)
            .background(Capsule().fill(SpendingProgress.Level.exceeded.color))
            // The value of the tab says it in words.
            .accessibilityHidden(true)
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
