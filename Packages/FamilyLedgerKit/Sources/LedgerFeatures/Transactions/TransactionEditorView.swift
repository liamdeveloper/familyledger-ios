import LedgerCore
import SwiftUI

/// Adds or edits a transaction. Shown in a sheet inside a `NavigationStack`.
struct TransactionEditorView: View {
    @State private var model: TransactionEditorModel

    init(model: TransactionEditorModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        EntryForm(model: model, canSave: model.canSave, save: save) {
            FormDateRow(title: Text("Date", bundle: .module), selection: $model.date)
        } footer: {
        }
        .navigationTitle(model.isNew ? Text("New Transaction", bundle: .module) : Text("Edit Transaction", bundle: .module))
    }

    private func save() -> EntryFormFailure? {
        switch model.save() {
        case .saved: nil
        case .invalid, .failed: .notSaved
        case .deleted: EntryFormFailure(title: Text("This Transaction Was Deleted", bundle: .module), closesForm: true)
        }
    }
}
