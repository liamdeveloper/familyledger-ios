import LedgerCore
import SwiftUI

/// Chooses a category, with children indented under their parent. Pushed from a form.
struct CategoryPicker: View {
    let groups: [CategoryTree.Group]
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
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .ledgerRow()
    }
}

/// Icon and name of a category in a list. Children are smaller and indented.
struct CategoryLabel: View {
    let category: LedgerCore.Category
    let isChild: Bool

    var body: some View {
        HStack(spacing: 12) {
            CategoryIcon(category, size: isChild ? 32 : 42)
            Text(verbatim: category.name)
                .fontWeight(isChild ? .regular : .semibold)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, isChild ? 54 : 0)
    }
}
