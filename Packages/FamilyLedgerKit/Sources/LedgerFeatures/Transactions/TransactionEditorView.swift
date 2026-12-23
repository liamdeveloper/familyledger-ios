import LedgerCore
import SwiftUI

/// Adds or edits a transaction. Shown in a sheet inside a `NavigationStack`.
struct TransactionEditorView: View {
    private enum Field {
        case amount
        case note
    }

    @State private var model: TransactionEditorModel
    @State private var failure: TransactionEditorModel.SaveOutcome?
    @State private var isChoosingCategory = false
    @State private var isTypingAtNoteEnd = false
    @FocusState private var focusedField: Field?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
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
                .ledgerSurface()
            } else {
                form
            }
        }
        .ledgerScreen()
        .navigationTitle(model.isNew ? Text("New Transaction", bundle: .module) : Text("Edit Transaction", bundle: .module))
        .inlineNavigationTitle()
        .toolbar {
            CancelToolbarItem { dismiss() }
        }
        .navigationDestination(isPresented: $isChoosingCategory) {
            CategoryPicker(groups: model.categoryGroups, selection: $model.categoryId)
        }
    }

    private var failureTitle: Text {
        failure == .deleted
            ? Text("This Transaction Was Deleted", bundle: .module)
            : Text("Couldn't Save the Change", bundle: .module)
    }

    private var form: some View {
        VStack(spacing: 0) {
            if !dynamicTypeSize.isAccessibilitySize { header }
            ScrollViewReader { scroll in
                List {
                    if dynamicTypeSize.isAccessibilitySize { header.headerRow() }
                    Group {
                        categoryRow
                        walletRow
                        dateRow
                        noteRow
                            .id(Field.note)
                    }
                    .ledgerRow()
                }
                .ledgerList()
                .contentMargins(.top, dynamicTypeSize.isAccessibilitySize ? 0 : 14, for: .scrollContent)
                .scrollDismissesKeyboard(.interactively)
                // Keeps the line being typed above the Save button. Watch the list's height, not
                // the field's: scrolling when the field changes height has no effect. Not for an
                // edit higher up in a long note, which the scroll would push out of view.
                .onScrollGeometryChange(for: CGFloat.self, of: \.contentSize.height) { old, new in
                    guard focusedField == .note, isTypingAtNoteEnd, new > old else { return }
                    scroll.scrollTo(Field.note, anchor: .bottom)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    // The number pad has no return key, and return adds a line in the note.
                    SaveBar(isEnabled: model.canSave, dismissKeyboard: focusedField == nil ? nil : { focusedField = nil }) {
                        let outcome = model.save()
                        if outcome == .saved { dismiss() } else { failure = outcome }
                    }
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
            .ledgerSurface()
        }
    }

    private var header: some View {
        VStack(spacing: 4) {
            Text("Amount", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(Theme.onHeaderSecondary)
                .accessibilityHidden(true)
            TextField(text: $model.amountText, prompt: Text(verbatim: "0").foregroundStyle(Theme.onHeaderSecondary)) {
                Text("Amount", bundle: .module)
            }
            .accessibilityLabel(Text("Amount", bundle: .module))
            .font(.largeTitle.bold())
            .monospacedDigit()
            .minimumScaleFactor(0.5)
            .multilineTextAlignment(.center)
            .amountKeyboard(allowsNegative: false)
            .focused($focusedField, equals: .amount)
            .tint(Theme.accent)
            amountHint
                .font(.subheadline)
                .multilineTextAlignment(.center)
            KindPicker(selection: $model.kind)
                .padding(.top, 8)
        }
        .foregroundStyle(Theme.onHeader)
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 20)
    }

    @ViewBuilder
    private var amountHint: some View {
        if let amount = model.amount {
            Text(verbatim: amount.formatted())
        } else if model.amountText.isEmpty {
            // Keeps the header's height the same once an amount is typed.
            Text(verbatim: " ").accessibilityHidden(true)
        } else {
            Text("Enter a whole number of đồng greater than zero, up to 15 digits.", bundle: .module)
                .foregroundStyle(Theme.onHeaderError)
        }
    }

    private var categoryRow: some View {
        Button {
            // A field left focused gets the keyboard back on return, and then it covers Save.
            focusedField = nil
            isChoosingCategory = true
        } label: {
            HStack {
                FormRowLabel(
                    symbol: model.selectedCategory.map { IconCode.symbolName(for: $0.icon) } ?? "square.grid.2x2",
                    colorHex: model.selectedCategory?.colorHex ?? "#8E8E93",
                    title: model.selectedParent.map { Text(verbatim: $0.name) } ?? Text("Category", bundle: .module),
                    value: model.selectedCategory.map { Text(verbatim: $0.name) } ?? Text("Choose", bundle: .module)
                )
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.inkSecondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var walletRow: some View {
        Menu {
            Picker(selection: $model.walletId) {
                ForEach(model.availableWallets) { wallet in
                    Label {
                        Text(verbatim: wallet.name)
                    } icon: {
                        Image(systemName: IconCode.symbolName(for: wallet.icon))
                    }
                    .tag(Optional(wallet.id))
                }
            } label: {
                Text("Wallet", bundle: .module)
            }
        } label: {
            HStack {
                if let wallet = model.selectedWallet {
                    FormRowLabel(CategoryIcon(wallet, size: 46), title: Text("Wallet", bundle: .module), value: Text(verbatim: wallet.name))
                } else {
                    FormRowLabel(symbol: "wallet.bifold", colorHex: "#8E8E93", title: Text("Wallet", bundle: .module), value: Text("Choose", bundle: .module))
                }
                Image(systemName: "chevron.up.chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.inkSecondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var dateRow: some View {
        HStack(spacing: 12) {
            CategoryIcon(symbol: "calendar", colorHex: "#007AFF", size: 46)
            DatePicker(selection: $model.date, displayedComponents: .date) {
                Text("Date", bundle: .module).fontWeight(.semibold)
            }
            // The date never wraps: any larger and it pushes the row off the screen on iOS 18.
            .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        }
    }

    private var noteRow: some View {
        HStack(spacing: 12) {
            CategoryIcon(symbol: "note.text", colorHex: "#FFCC00", size: 46)
            TextField(text: $model.note, axis: .vertical) {
                Text("Note", bundle: .module)
            }
            .focused($focusedField, equals: .note)
            .onChange(of: model.note) { old, new in isTypingAtNoteEnd = new.hasPrefix(old) }
        }
    }
}

/// A form row with an icon, a small title and the chosen value.
private struct FormRowLabel: View {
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
