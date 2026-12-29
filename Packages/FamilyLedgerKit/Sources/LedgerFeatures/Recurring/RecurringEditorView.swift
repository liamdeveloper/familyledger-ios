import LedgerCore
import SwiftUI

/// Adds a recurring transaction. Shown in a sheet inside a `NavigationStack`.
struct RecurringEditorView: View {
    @State private var model: RecurringEditorModel

    init(model: RecurringEditorModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        EntryForm(model: model, canSave: model.canSave, save: save) {
            frequencyRow
            FormDateRow(
                title: Text("Starts", bundle: .module), selection: date(of: $model.startDay), earliest: start(of: model.earliestStart)
            )
            if model.usesLastDayOfShorterMonths {
                Text("Shorter months use their last day.", bundle: .module)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSecondary)
                    .padding(.leading, 58)
            }
            endToggle
            if let endDay = model.endDay {
                FormDateRow(
                    title: Text("Last Day", bundle: .module),
                    selection: date(of: Binding(get: { endDay }, set: { model.endDay = $0 })),
                    earliest: start(of: model.startDay)
                )
            }
        }
        .navigationTitle(Text("New Recurring", bundle: .module))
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

#Preview {
    NavigationStack {
        RecurringEditorView(model: RecurringEditorModel(
            wallets: [Wallet(name: "Cash", icon: "cash", initialBalance: 1_000_000)], categories: HouseholdDefaults.categories(),
            repository: InMemoryRecurringRuleRepository(store: InMemoryLedgerStore()), userID: UserID(rawValue: "preview")
        ))
    }
}
