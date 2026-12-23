import LedgerCore
import SwiftUI

/// The month in the navigation bar, between buttons for the months before and after it.
struct MonthBar: ToolbarContent {
    let month: MonthKey
    let calendar: Calendar
    let showPrevious: () -> Void
    let showNext: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Button(action: showPrevious) {
                Label {
                    Text("Previous Month", bundle: .module)
                } icon: {
                    Image(systemName: "chevron.left")
                }
            }
        }
        ToolbarItem(placement: .principal) {
            Text(month.firstDay(in: calendar), format: .dateTime.month(.wide).year())
                .font(.headline)
                .foregroundStyle(Theme.onHeader)
                .accessibilityAddTraits(.isHeader)
        }
        ToolbarItem(placement: .primaryAction) {
            Button(action: showNext) {
                Label {
                    Text("Next Month", bundle: .module)
                } icon: {
                    Image(systemName: "chevron.right")
                }
            }
        }
    }
}

extension MonthKey {
    /// Noon on the first day of the month, for formatting the month's name.
    func firstDay(in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: 1, hour: 12)) ?? .distantPast
    }
}

extension View {
    /// Runs `action` when the user comes to this screen, from another tab or from outside the app.
    func onReturn(perform action: @escaping () -> Void) -> some View {
        modifier(ReturnObserver(action: action))
    }
}

private struct ReturnObserver: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    let action: () -> Void

    func body(content: Content) -> some View {
        content
            // `onAppear` covers a return to the app on another tab.
            .onAppear(perform: action)
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { action() }
            }
    }
}
