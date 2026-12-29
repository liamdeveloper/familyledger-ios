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

/// A form row that opens a menu.
struct FormMenuRow<Label: View, Content: View>: View {
    @ViewBuilder let label: Label
    @ViewBuilder let menu: Content

    var body: some View {
        Menu {
            menu
        } label: {
            HStack {
                label
                Image(systemName: "chevron.up.chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.inkSecondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A form row with a date.
struct FormDateRow: View {
    let title: Text
    @Binding var selection: Date
    /// The earliest date that can be chosen, or `nil` for any.
    var earliest: Date?

    var body: some View {
        HStack(spacing: 12) {
            CategoryIcon(symbol: "calendar", colorHex: "#007AFF", size: 46)
            Group {
                if let earliest {
                    DatePicker(selection: $selection, in: earliest..., displayedComponents: .date) { label }
                } else {
                    DatePicker(selection: $selection, displayedComponents: .date) { label }
                }
            }
            // The date never wraps: any larger and it pushes the row off the screen on iOS 18.
            .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        }
    }

    private var label: some View { title.fontWeight(.semibold) }
}
