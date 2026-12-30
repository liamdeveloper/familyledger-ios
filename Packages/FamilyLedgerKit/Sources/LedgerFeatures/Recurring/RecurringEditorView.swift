import LedgerCore
import SwiftUI

/// Adds, changes or stops a recurring transaction. Shown in a sheet inside a `NavigationStack`.
struct RecurringEditorView: View {
    @State private var model: RecurringEditorModel
    @State private var isConfirmingStop = false
    @State private var stopFailed = false
    @Environment(\.dismiss) private var dismiss

    init(model: RecurringEditorModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        EntryForm(model: model, canSave: model.canSave, save: save) {
            if model.isScheduleLocked {
                lockedSchedule
            } else {
                frequencyRow
                FormDateRow(
                    title: Text("Starts", bundle: .module), selection: date(of: $model.startDay),
                    earliest: start(of: model.earliestDay)
                )
            }
            if model.usesLastDayOfShorterMonths {
                hint(Text("Shorter months use their last day.", bundle: .module))
            }
            endToggle
            if let endDay = model.endDay {
                FormDateRow(
                    title: Text("Last Day", bundle: .module),
                    selection: date(of: Binding(get: { endDay }, set: { model.endDay = $0 })),
                    earliest: start(of: model.earliestEnd)
                )
            }
        } footer: {
            if !model.isNew { stopButton }
        }
        .navigationTitle(model.isNew ? Text("New Recurring", bundle: .module) : Text("Edit Recurring", bundle: .module))
    }

    private var frequencyRow: some View {
        FormMenuRow {
            FormRowLabel(
                symbol: "repeat", colorHex: "#5856D6", title: Text("Repeats", bundle: .module),
                value: Text(verbatim: model.frequency.title)
            )
        } menu: {
            Picker(selection: $model.frequency) {
                ForEach(RecurrenceFrequency.allCases, id: \.self) { frequency in
                    Text(verbatim: frequency.title).tag(frequency)
                }
            } label: {
                Text("Repeats", bundle: .module)
            }
        }
    }

    /// After the first date both are only shown.
    @ViewBuilder
    private var lockedSchedule: some View {
        FormRowLabel(
            symbol: "repeat", colorHex: "#5856D6", title: Text("Repeats", bundle: .module),
            value: Text(verbatim: model.frequency.title)
        )
        .accessibilityElement(children: .combine)
        FormRowLabel(
            symbol: "calendar", colorHex: "#007AFF", title: Text("Starts", bundle: .module),
            value: Text(model.startDay.noon(in: model.calendar), format: .dateTime.day().month().year())
        )
        .accessibilityElement(children: .combine)
        hint(Text(
            "Repeats and Starts can't be changed after the first date. To change them, stop this one and add a new one.",
            bundle: .module
        ))
    }

    /// Lines up with the text of the rows, not with their icons.
    private func hint(_ text: Text) -> some View {
        text
            .font(.footnote)
            .foregroundStyle(Theme.inkSecondary)
            .padding(.leading, 58)
    }

    /// Asks first, because there is no way back.
    private var stopButton: some View {
        Button(role: .destructive) {
            isConfirmingStop = true
        } label: {
            Text("Stop Repeating", bundle: .module)
                .foregroundStyle(Theme.negative)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .alert(Text("Stop this recurring transaction?", bundle: .module), isPresented: $isConfirmingStop) {
            Button(role: .destructive) {
                if model.stop() { dismiss() } else { stopFailed = true }
            } label: {
                Text("Stop", bundle: .module)
            }
            Button(role: .cancel) {} label: {
                Text("Cancel", bundle: .module)
            }
        } message: {
            Text("It will not be due again, and it can't be started again. Transactions you already have stay as they are.", bundle: .module)
        }
        .alert(Text("Couldn't Save the Change", bundle: .module), isPresented: $stopFailed) {}
    }

    private var endToggle: some View {
        HStack(spacing: 12) {
            CategoryIcon(symbol: "flag.checkered", colorHex: "#FF2D55", size: 46)
            Toggle(isOn: $model.hasEnd) {
                Text("Ends", bundle: .module).fontWeight(.semibold)
            }
        }
    }

    private func save() -> EntryFormFailure? {
        switch model.save() {
        case .saved: nil
        case .invalid, .failed: .notSaved
        case .startPassed:
            EntryFormFailure(
                title: Text("The Start Date Has Passed", bundle: .module),
                message: Text("Choose today or a later date.", bundle: .module)
            )
        case .endPassed:
            EntryFormFailure(
                title: Text("The Last Day Has Passed", bundle: .module),
                message: Text("Choose today or a later date.", bundle: .module)
            )
        case .over:
            EntryFormFailure(
                title: Text("This Recurring Transaction Has Ended", bundle: .module),
                message: Text("It was stopped, or its last day has passed. To go on, add a new one.", bundle: .module),
                closesForm: true
            )
        case .outdated:
            EntryFormFailure(
                title: Text("The Dates Have Changed", bundle: .module),
                message: Text(
                    "The first date has passed, or another device changed the dates. Open it again to see what can still be changed.",
                    bundle: .module
                ),
                closesForm: true
            )
        }
    }

    /// The date picker works with moments, the rule with days.
    private func date(of day: Binding<DayKey>) -> Binding<Date> {
        Binding(
            get: { day.wrappedValue.noon(in: model.calendar) },
            set: { day.wrappedValue = DayKey(date: $0, calendar: model.calendar) }
        )
    }

    private func start(of day: DayKey) -> Date { model.calendar.startOfDay(for: day.noon(in: model.calendar)) }
}

private struct EditorPreview: View {
    let mode: RecurringEditorModel.Mode
    let wallet: Wallet
    let categories: [LedgerCore.Category]

    var body: some View {
        NavigationStack {
            RecurringEditorView(model: RecurringEditorModel(
                mode: mode, wallets: [wallet], categories: categories,
                repository: InMemoryRecurringRuleRepository(store: InMemoryLedgerStore()),
                userID: UserID(rawValue: "preview"), latestVersion: { _ in nil }
            ))
        }
    }
}

#Preview("New") {
    EditorPreview(
        mode: .create, wallet: Wallet(name: "Cash", icon: "cash", initialBalance: 1_000_000),
        categories: HouseholdDefaults.categories()
    )
}

#Preview("After the first date") {
    let wallet = Wallet(name: "Cash", icon: "cash", initialBalance: 1_000_000)
    let categories = HouseholdDefaults.categories()
    let rule = RecurringRule(
        amount: 5_000_000, kind: .expense, walletId: wallet.id, categoryId: categories[0].id, frequency: .monthly,
        startDay: DayKey(date: .now, calendar: .ledger).adding(days: -40), createdBy: UserID(rawValue: "preview")
    )
    EditorPreview(mode: .edit(rule), wallet: wallet, categories: categories)
}
