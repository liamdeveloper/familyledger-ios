import SwiftUI

/// A grid of SF Symbols with the selected one highlighted. Used by the wallet and category forms.
struct IconPicker: View {
    let icons: [String]
    @Binding var selection: String
    let tint: Color

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 44))], spacing: 12) {
            ForEach(icons, id: \.self) { icon in
                Button {
                    selection = icon
                } label: {
                    Image(systemName: icon)
                        .font(.title3)
                        .frame(width: 44, height: 44)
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
