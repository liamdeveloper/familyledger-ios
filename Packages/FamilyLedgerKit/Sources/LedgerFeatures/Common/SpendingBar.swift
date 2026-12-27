import LedgerCore
import SwiftUI

/// A bar that fills up as money is spent: green, orange from 80%, red from 100%.
struct SpendingBar: View {
    /// `nil` shows an empty bar.
    let progress: SpendingProgress?
    let height: CGFloat
    /// The color of the empty part.
    let track: Color

    var body: some View {
        GeometryReader { geometry in
            if let progress {
                Capsule()
                    .fill(progress.level.color)
                    .frame(width: geometry.size.width * CGFloat(min(progress.percent, 100)) / 100)
            }
        }
        .frame(height: height)
        .background(track)
        .clipShape(Capsule())
        .animation(.default, value: progress)
        // The text next to it says the same.
        .accessibilityHidden(true)
    }
}
