import LedgerCore
import SwiftUI

/// Creates or edits a category. Shown in a sheet inside a `NavigationStack`.
struct CategoryEditorView: View {
    @State private var model: CategoryEditorModel
    @State private var saveFailed = false
    @Environment(\.dismiss) private var dismiss

    init(model: CategoryEditorModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        Form {
            Section {
                HStack {
                    CategoryIcon(icon: model.icon, colorHex: model.colorHex, size: 36)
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
            Section {
                colorGrid
            } header: {
                Text("Color", bundle: .module)
            }
            Section {
                IconPicker(icons: CategoryEditorModel.icons, selection: $model.icon, tint: Color(hex: model.colorHex))
            } header: {
                Text("Icon", bundle: .module)
            }
        }
        .navigationTitle(model.isNew ? Text("New Category", bundle: .module) : Text("Edit Category", bundle: .module))
        .inlineNavigationTitle()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button {
                    dismiss()
                } label: {
                    Text("Cancel", bundle: .module)
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    if model.save() { dismiss() } else { saveFailed = true }
                } label: {
                    Text("Save", bundle: .module)
                }
                .disabled(!model.canSave)
            }
        }
        .alert(Text("Couldn't Save the Change", bundle: .module), isPresented: $saveFailed) {}
    }

    private var colorGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 36))], spacing: 12) {
            ForEach(CategoryEditorModel.colors, id: \.self) { hex in
                Button {
                    model.colorHex = hex
                } label: {
                    Circle()
                        .fill(Color(hex: hex))
                        .frame(width: 32, height: 32)
                        .overlay {
                            if hex == model.colorHex {
                                Image(systemName: "checkmark")
                                    .font(.caption.bold())
                                    .foregroundStyle(.white)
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
            repository: InMemoryCategoryRepository(store: InMemoryLedgerStore())
        ))
    }
}
