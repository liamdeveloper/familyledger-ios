import SwiftUI

/// A form row with an icon, a small title and the chosen value.
struct FormRowLabel: View {
    let icon: CategoryIcon
    let title: Text
    let value: Text

    init(_ icon: CategoryIcon, title: Text, value: Text) {
        self.icon = icon
        self.title = title
        self.value = value
    }

    init(symbol: String, colorHex: String, title: Text, value: Text) {
        self.init(CategoryIcon(symbol: symbol, colorHex: colorHex, size: 46), title: title, value: value)
    }

    var body: some View {
        HStack(spacing: 12) {
            icon
            VStack(alignment: .leading, spacing: 2) {
                title
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSecondary)
                value
                    .fontWeight(.semibold)
                    .foregroundStyle(Theme.ink)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
