import LedgerCore
import SwiftUI

/// Chooses a category, with children indented under their parent. Pushed from a form.
struct CategoryPicker: View {
    let groups: [CategoryTree.Group]
    /// Cannot be chosen; a disabled button is dimmed. Leaving them out would show their children without a parent.
    var unavailable: Set<LedgerCore.Category.ID> = []
    @Binding var selection: LedgerCore.Category.ID?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            ForEach(groups) { group in
                row(for: group.category)
                ForEach(group.children) { child in
                    row(for: child, isChild: true)
                }
            }
        }
        .ledgerList()
        .contentMargins(.top, 14, for: .scrollContent)
        .ledgerSurface()
        .ledgerScreen()
        .navigationTitle(Text("Category", bundle: .module))
        .inlineNavigationTitle()
    }

    private func row(for category: LedgerCore.Category, isChild: Bool = false) -> some View {
        let isSelected = category.id == selection
        return Button {
            selection = category.id
            dismiss()
        } label: {
            HStack(spacing: 12) {
                CategoryLabel(category: category, isChild: isChild)
                if isSelected {
                    Image(systemName: "checkmark")
                        .fontWeight(.semibold)
                        .foregroundStyle(Theme.tint)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(unavailable.contains(category.id))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .ledgerRow()
    }
}

/// Icon and name of a category in a list. Children are smaller and indented.
struct CategoryLabel: View {
    /// `nil` for a category that is not stored.
    let category: LedgerCore.Category?
    let isChild: Bool
    /// Shown instead of the category's name.
    var title: String?

    private static let spacing: CGFloat = 12
    private static func iconSize(isChild: Bool) -> CGFloat { isChild ? 32 : 42 }
    private static func indent(isChild: Bool) -> CGFloat { isChild ? iconSize(isChild: false) + spacing : 0 }

    /// Where the name begins, to align other text with it.
    static func textInset(isChild: Bool) -> CGFloat { indent(isChild: isChild) + iconSize(isChild: isChild) + spacing }

    var body: some View {
        HStack(spacing: Self.spacing) {
            CategoryIcon(category, size: Self.iconSize(isChild: isChild))
            Text(verbatim: title ?? category.displayName)
                .fontWeight(isChild ? .regular : .semibold)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, Self.indent(isChild: isChild))
    }
}
