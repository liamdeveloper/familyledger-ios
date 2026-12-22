import LedgerCore
import SwiftUI

/// Adds or edits a transaction. Shown in a sheet inside a `NavigationStack`.
struct TransactionEditorView: View {
    @State private var model: TransactionEditorModel
    @State private var failure: TransactionEditorModel.SaveOutcome?
    @FocusState private var isAmountFocused: Bool
    @Environment(\.dismiss) private var dismiss
    private let hasActiveWallet: Bool

    init(model: TransactionEditorModel, hasActiveWallet: Bool) {
        _model = State(initialValue: model)
        self.hasActiveWallet = hasActiveWallet
    }

    var body: some View {
        Group {
            if model.isNew && !hasActiveWallet {
                ContentUnavailableView {
                    Label {
                        Text("No Wallets", bundle: .module)
                    } icon: {
                        Image(systemName: "wallet.bifold")
                    }
                } description: {
                    Text("Add a wallet in the Wallets tab before adding transactions.", bundle: .module)
                }
            } else {
                form
            }
        }
        .navigationTitle(model.isNew ? Text("New Transaction", bundle: .module) : Text("Edit Transaction", bundle: .module))
        .inlineNavigationTitle()
        .toolbar {
            // The number pad has no return key.
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button {
                    isAmountFocused = false
                } label: {
                    Text("Done", bundle: .module)
                }
            }
            ToolbarItem(placement: .cancellationAction) {
                Button {
                    dismiss()
                } label: {
                    Text("Cancel", bundle: .module)
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    let outcome = model.save()
                    if outcome == .saved { dismiss() } else { failure = outcome }
                } label: {
                    Text("Save", bundle: .module)
                }
                .disabled(!model.canSave)
            }
        }
        .alert(failureTitle, isPresented: Binding(
            get: { failure != nil },
            set: { if !$0 { failure = nil } }
        )) {
            Button {
                if failure == .deleted { dismiss() }
                failure = nil
            } label: {
                Text("OK", bundle: .module)
            }
        }
    }

    private var failureTitle: Text {
        failure == .deleted
            ? Text("This Transaction Was Deleted", bundle: .module)
            : Text("Couldn't Save the Change", bundle: .module)
    }

    private var form: some View {
        Form {
            Section {
                Picker(selection: $model.kind) {
                    ForEach(TransactionKind.displayOrder, id: \.self) { kind in
                        Text(verbatim: kind.title).tag(kind)
                    }
                } label: {
                    Text("Type", bundle: .module)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            Section {
                TextField(text: $model.amountText) {
                    Text(verbatim: "0")
                }
                .font(.title.monospacedDigit())
                .amountKeyboard(allowsNegative: false)
                .focused($isAmountFocused)
            } header: {
                Text("Amount", bundle: .module)
            } footer: {
                if let amount = model.amount {
                    Text(verbatim: amount.formatted())
                } else if !model.amountText.isEmpty {
                    Text("Enter a whole number of đồng greater than zero, up to 15 digits.", bundle: .module)
                        .foregroundStyle(.red)
                }
            }
            Section {
                Picker(selection: $model.categoryId) {
                    Text("Choose", bundle: .module).tag(LedgerCore.Category.ID?.none)
                    ForEach(model.availableCategories) { category in
                        Label {
                            Text(verbatim: category.name)
                        } icon: {
                            Image(systemName: category.icon)
                        }
                        .tag(Optional(category.id))
                    }
                } label: {
                    Text("Category", bundle: .module)
                }
                Picker(selection: $model.walletId) {
                    if model.walletId == nil {
                        Text("Choose", bundle: .module).tag(Wallet.ID?.none)
                    }
                    ForEach(model.availableWallets) { wallet in
                        Label {
                            Text(verbatim: wallet.name)
                        } icon: {
                            Image(systemName: wallet.icon)
                        }
                        .tag(Optional(wallet.id))
                    }
                } label: {
                    Text("Wallet", bundle: .module)
                }
                DatePicker(selection: $model.date, displayedComponents: .date) {
                    Text("Date", bundle: .module)
                }
            }
            Section {
                TextField(text: $model.note, axis: .vertical) {
                    Text("Note", bundle: .module)
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
    }
}
