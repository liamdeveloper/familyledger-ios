import LedgerCore
import SwiftUI

/// Every color and shape of the app's look, in one place. Views use these names and never
/// write a color of their own.
///
/// The header stays deep green in both appearances; the surface below it follows Light and
/// Dark Mode.
enum Theme {
    // MARK: Header

    static let header = Color(light: headerLight, dark: headerDark)
    static let headerLight = "#0D4F4B"
    static let headerDark = "#0A3D3A"
    /// Controls that sit on the header, and the empty part of the progress bar.
    static let headerControl = Color(hex: "#1C6B66")
    static let onHeader = Color.white
    static let onHeaderSecondary = Color(hex: "#B9E0DC")
    static let onHeaderError = Color(hex: "#FFB4AB")

    static let tabBar = Color(hex: "#0D4F4B")

    // MARK: Surface

    static let surface = Color(light: "#FFFFFF", dark: "#102624")
    /// Grouped form sections on the surface.
    static let card = Color(light: "#EFF5F4", dark: "#1A3532")
    static let ink = Color(light: "#0C2F2D", dark: "#F1FAF8")
    static let inkSecondary = Color(light: "#48645F", dark: "#A5C4BF")
    static let income = Color(light: "#0B7A4B", dark: "#6FE0A8")
    /// The empty part of a progress bar.
    static let track = Color(light: "#D5E3E1", dark: "#2A4A46")
    /// Negative balances and form errors.
    static let negative = Color(light: "#B3261E", dark: "#FF9D94")
    /// Text buttons and selection on the surface.
    static let tint = Color(light: "#0D4F4B", dark: "#6FE0A8")

    // MARK: Actions

    static let accent = Color(hex: "#FF8A5C")
    /// Dark ink for the accent color, category colors and white capsules, in both appearances.
    static let onLight = Color(hex: "#0C2F2D")

    static let surfaceRadius: CGFloat = 32

    /// A stored category color softened with white, so dark symbols are readable on all of them.
    static func pastel(_ hex: String) -> Color {
        guard let rgb = Color.rgb(fromHex: hex) else { return Color(hex: "#C7D1CF") }
        func soften(_ value: Double) -> Double { value + (1 - value) * 0.4 }
        return Color(red: soften(rgb.red), green: soften(rgb.green), blue: soften(rgb.blue))
    }
}

extension SpendingProgress.Level {
    var color: Color {
        switch self {
        case .normal: Color(hex: "#5FD98F")
        case .warning: Color(hex: "#FFA51F")
        case .exceeded: Color(hex: "#FF5A52")
        }
    }

    /// Goes with the color, for people who cannot tell the colors apart.
    var symbolName: String? {
        switch self {
        case .normal: nil
        case .warning: "exclamationmark.triangle.fill"
        case .exceeded: "exclamationmark.circle.fill"
        }
    }
}

/// The rounded sheet that holds a screen's content below the header.
private struct SurfaceShape: ViewModifier {
    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: Theme.surfaceRadius, topTrailingRadius: Theme.surfaceRadius)
    }

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { shape.fill(Theme.surface).ignoresSafeArea(edges: .bottom) }
            .mask { shape.ignoresSafeArea(edges: .bottom) }
            // `ledgerNavigation` makes everything on the header white; undo that here. An alert
            // takes the tint of the view it is attached to: attach it to the surface's content,
            // or its buttons are white on white.
            .tint(Theme.tint)
    }
}

extension View {
    func ledgerSurface() -> some View { modifier(SurfaceShape()) }

    /// White toolbar and back buttons, for a `NavigationStack` whose screens have a header.
    func ledgerNavigation() -> some View { tint(Theme.onHeader) }

    /// Header color behind the whole screen and its navigation bar.
    func ledgerScreen() -> some View {
        background { Theme.header.ignoresSafeArea() }
            .foregroundStyle(Theme.ink)
            .modifier(HeaderNavigationBar())
    }

    /// A plain list on the surface, without separators or system backgrounds.
    func ledgerList() -> some View {
        listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 0)
            .compactSections()
    }

    /// - Parameter trailing: Smaller for rows that end in a button with its own padding.
    func ledgerRow(trailing: CGFloat = 20) -> some View {
        listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 8, leading: 20, bottom: 8, trailing: trailing))
    }

    /// The header as the first row of a list, edge to edge. Used at accessibility text sizes,
    /// where a header fixed above the list would leave no room for the list.
    func headerRow() -> some View {
        frame(maxWidth: .infinity)
            .listRowBackground(Theme.header)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets())
    }
}

extension View {
    /// A form or grouped list on the surface. Its margins are set here because iPhone Duo
    /// drops the system's at the top and next to the status bar, so cards touch the edges.
    func ledgerGroupedList() -> some View {
        scrollContentBackground(.hidden)
            .contentMargins(.top, 24, for: .scrollContent)
            // 20 in total, like the Save button. The padding keeps the list off the safe area's
            // edge: at the edge it extends below the status bar, and its margin starts there.
            .contentMargins(.horizontal, 16, for: .scrollContent)
            .padding(.horizontal, 4)
    }

    /// A grouped form on the surface, with the Save button below it.
    /// - Parameter dismissKeyboard: See `SaveBar`.
    func ledgerForm(canSave: Bool, dismissKeyboard: (() -> Void)? = nil, save: @escaping () -> Void) -> some View {
        ledgerGroupedList()
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) { SaveBar(isEnabled: canSave, dismissKeyboard: dismissKeyboard, action: save) }
            .ledgerSurface()
            .ledgerScreen()
    }
}

/// The Cancel button of a form, as plain white text on the header.
struct CancelToolbarItem: ToolbarContent {
    let action: () -> Void

    var body: some ToolbarContent {
        #if os(iOS)
        // In a sheet the glass behind toolbar buttons is light, which hides white text.
        if #available(iOS 26, *) {
            item.sharedBackgroundVisibility(.hidden)
        } else {
            item
        }
        #else
        item
        #endif
    }

    private var item: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(action: action) {
                Text("Cancel", bundle: .module).foregroundStyle(Theme.onHeader)
            }
        }
    }
}

/// The main action of a screen or form.
struct AccentButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.onLight)
            .padding(.horizontal, 24)
            .frame(minHeight: 56)
            .background(Capsule().fill(Theme.accent))
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.4)
            .contentShape(Capsule())
    }
}

/// The Save button at the bottom of every form. It stays above the keyboard.
struct SaveBar: View {
    let isEnabled: Bool
    /// Set while a field without a return key is being edited; adds a button that closes the
    /// keyboard. It is here and not in the keyboard's toolbar, which would cover Save.
    var dismissKeyboard: (() -> Void)?
    let action: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: action) {
                Text("Save", bundle: .module).frame(maxWidth: .infinity)
            }
            .buttonStyle(AccentButtonStyle())
            .disabled(!isEnabled)
            if let dismissKeyboard {
                Button(action: dismissKeyboard) {
                    Image(systemName: "keyboard.chevron.compact.down")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 56, height: 56)
                        .background(Circle().fill(Theme.card))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Done", bundle: .module))
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(Theme.surface)
    }
}

/// Opens the edit form of a list row, so a tap on the row itself changes nothing.
struct InfoButton: View {
    let name: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "info.circle")
                .font(.title3)
                .foregroundStyle(Theme.inkSecondary)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        // Without this, a list row with one button sends every tap on the row to it.
        .buttonStyle(.borderless)
        // Leaves the room to the name and the amount.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityLabel(Text("Edit \(name)", bundle: .module))
    }
}

/// Expense or income, on the header or on the surface.
struct KindPicker: View {
    @Binding var selection: TransactionKind

    var body: some View {
        HStack(spacing: 0) {
            ForEach(TransactionKind.displayOrder, id: \.self) { kind in
                let isSelected = kind == selection
                Button {
                    selection = kind
                } label: {
                    Text(verbatim: kind.title)
                        .font(.subheadline.weight(isSelected ? .semibold : .regular))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .foregroundStyle(isSelected ? Theme.onLight : Theme.onHeader)
                        .padding(.horizontal, 12)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Capsule().fill(isSelected ? Color.white : .clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Capsule().fill(Theme.headerControl))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Type", bundle: .module))
    }
}
