import LedgerCore
import SwiftUI

/// Creates or edits a category. Shown in a sheet inside a `NavigationStack`.
struct CategoryEditorView: View {
    @State private var model: CategoryEditorModel
    @State private var saveFailed = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .caption) private var scaledSwatchSize = 32.0

    /// Grows with the text size, but still leaves room for several columns.
    private var swatchSize: CGFloat { min(scaledSwatchSize, 60) }

    init(model: CategoryEditorModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        Form {
            Section {
                HStack {
                    CategoryIcon(iconCode: model.icon, colorHex: model.colorHex, size: 36)
                    TextField(text: $model.name) {
                        Text("Name", bundle: .module)
                    }
                }
                LabeledContent {
                    Text(verbatim: model.kind.title)
                } label: {
                    Text("Type", bundle: .module)
                }
            } footer: {
                if !model.isNew {
                    Text("The type can't be changed after the category is created.", bundle: .module)
                }
            }
            .listRowBackground(Theme.card)
            parentSection
                .listRowBackground(Theme.card)
            Section {
                colorGrid
            } header: {
                Text("Color", bundle: .module)
            }
            .listRowBackground(Theme.card)
            Section {
                IconPicker(icons: CategoryEditorModel.icons, selection: $model.icon, tint: Theme.tint)
            } header: {
                Text("Icon", bundle: .module)
            }
            .listRowBackground(Theme.card)
        }
        .alert(Text("Couldn't Save the Change", bundle: .module), isPresented: $saveFailed) {}
        .ledgerForm(canSave: model.canSave) {
            if model.save() { dismiss() } else { saveFailed = true }
        }
        .navigationTitle(model.isNew ? Text("New Category", bundle: .module) : Text("Edit Category", bundle: .module))
        .inlineNavigationTitle()
        .toolbar {
            CancelToolbarItem { dismiss() }
        }
    }

    @ViewBuilder
    private var parentSection: some View {
        if model.hasChildren {
            Section {
            } footer: {
                Text("A category with subcategories stays at the top level.", bundle: .module)
            }
        } else if !model.availableParents.isEmpty {
            Section {
                if dynamicTypeSize.isAccessibilitySize {
                    // The picker's own row cuts the chosen name to "…" instead of wrapping it.
                    Menu {
                        parentPicker
                    } label: {
                        VStack(alignment: .leading) {
                            Text("Parent Category", bundle: .module)
                            HStack {
                                parentName.multilineTextAlignment(.leading)
                                Spacer()
                                Image(systemName: "chevron.up.chevron.down").imageScale(.small)
                            }
                            .foregroundStyle(Theme.tint)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } else {
                    parentPicker
                }
            }
        }
    }

    private var parentName: Text {
        model.availableParents.first { $0.id == model.parentId }.map { Text(verbatim: $0.name) }
            ?? Text("None", bundle: .module)
    }

    private var parentPicker: some View {
        Picker(selection: $model.parentId) {
            Text("None", bundle: .module).tag(LedgerCore.Category.ID?.none)
            ForEach(model.availableParents) { category in
                Text(verbatim: category.name).tag(Optional(category.id))
            }
        } label: {
            Text("Parent Category", bundle: .module)
        }
    }

    private var colorGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: swatchSize + 4))], spacing: 12) {
            ForEach(CategoryEditorModel.colors, id: \.self) { hex in
                Button {
                    model.colorHex = hex
                } label: {
                    Circle()
                        .fill(Theme.pastel(hex))
                        .frame(width: swatchSize, height: swatchSize)
                        .overlay {
                            if hex == model.colorHex {
                                Image(systemName: "checkmark")
                                    .font(.system(size: swatchSize * 0.375, weight: .bold))
                                    .foregroundStyle(Theme.onLight)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: hex))
                .accessibilityAddTraits(hex == model.colorHex ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    NavigationStack {
        CategoryEditorView(model: CategoryEditorModel(
            mode: .create(.expense),
            categories: HouseholdDefaults.categories(),
            repository: InMemoryCategoryRepository(store: InMemoryLedgerStore())
        ))
    }
}
