import LedgerCore
import SwiftUI

/// Creates or edits a wallet. Shown in a sheet inside a `NavigationStack`.
struct WalletEditorView: View {
    @State private var model: WalletEditorModel
    @State private var saveFailed = false
    @Environment(\.dismiss) private var dismiss

    init(model: WalletEditorModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        Form {
            Section {
                TextField(text: $model.name) {
                    Text("Name", bundle: .module)
                }
            }
            Section {
                TextField(text: $model.initialBalanceText) {
                    Text(verbatim: "0")
                }
                .amountKeyboard(allowsNegative: true)
            } header: {
                Text("Initial Balance", bundle: .module)
            } footer: {
                if let balance = model.initialBalance {
                    Text(verbatim: balance.formatted())
                } else {
                    Text("Enter a whole number of đồng, up to 15 digits. Use a minus sign for debt.", bundle: .module)
                        .foregroundStyle(.red)
                }
            }
            Section {
                IconPicker(icons: WalletEditorModel.icons, selection: $model.icon, tint: .accentColor)
            } header: {
                Text("Icon", bundle: .module)
            }
        }
        .navigationTitle(model.isNew ? Text("New Wallet", bundle: .module) : Text("Edit Wallet", bundle: .module))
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
}

#Preview {
    NavigationStack {
        WalletEditorView(model: WalletEditorModel(
            mode: .create,
            repository: InMemoryWalletRepository(store: InMemoryLedgerStore())
        ))
    }
}
