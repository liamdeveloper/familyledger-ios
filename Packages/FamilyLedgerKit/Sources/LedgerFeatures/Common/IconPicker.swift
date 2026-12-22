import SwiftUI

/// A grid of SF Symbols with the selected one highlighted. Used by the wallet and category forms.
struct IconPicker: View {
    let icons: [String]
    @Binding var selection: String
    let tint: Color
    @ScaledMetric(relativeTo: .title3) private var scaledSize = 44.0

    /// Grows with the text size, but still leaves room for three columns.
    private var size: CGFloat { min(scaledSize, 80) }

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: size))], spacing: 12) {
            ForEach(icons, id: \.self) { icon in
                Button {
                    selection = icon
                } label: {
                    Image(systemName: icon)
                        .font(.system(size: size * 0.45))
                        .frame(width: size, height: size)
                        .background(
                            Circle().fill(icon == selection ? tint.opacity(0.2) : .clear)
                        )
                        .overlay(
                            Circle().strokeBorder(icon == selection ? tint : .clear, lineWidth: 2)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: icon))
                .accessibilityAddTraits(icon == selection ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }
}
