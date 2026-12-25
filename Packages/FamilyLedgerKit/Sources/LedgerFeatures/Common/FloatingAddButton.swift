import SwiftUI

/// The round + over the bottom right corner of a list, on tabs whose navigation bar has no room for it.
struct FloatingAddButton: View {
    /// Read by VoiceOver.
    let title: Text
    let action: () -> Void

    /// The bottom margin that lets the last row of the list scroll clear of the button.
    static let listMargin: CGFloat = 88

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Theme.onLight)
                .frame(width: 58, height: 58)
                .background(Circle().fill(Theme.accent))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .shadow(color: .black.opacity(0.3), radius: 8, y: 6)
        .accessibilityLabel(title)
        .padding(.trailing, 20)
        .padding(.bottom, 16)
    }
}
