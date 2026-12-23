import LedgerCore
import SwiftUI

/// A grid of icons with the selected one highlighted. Used by the wallet and category forms.
struct IconPicker: View {
    let icons: [IconCode]
    /// The stored code of the chosen icon.
    @Binding var selection: String
    let tint: Color
    @ScaledMetric(relativeTo: .title3) private var scaledSize = 44.0

    /// Grows with the text size, but still leaves room for three columns.
    private var size: CGFloat { min(scaledSize, 80) }

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: size))], spacing: 12) {
            ForEach(icons, id: \.self) { icon in
                Button {
                    selection = icon.rawValue
                } label: {
                    Image(systemName: icon.symbolName)
                        .font(.system(size: size * 0.45))
                        .frame(width: size, height: size)
                        .background(
                            Circle().fill(icon.rawValue == selection ? tint.opacity(0.2) : .clear)
                        )
                        .overlay(
                            Circle().strokeBorder(icon.rawValue == selection ? tint : .clear, lineWidth: 2)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: icon.rawValue))
                .accessibilityAddTraits(icon.rawValue == selection ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }
}
