import Charts
import LedgerCore
import SwiftUI

/// A bar for every day of the month.
struct ReportDayChart: View {
    let days: [MonthlyReport.Day]
    /// Gives the days their dates, for VoiceOver.
    let firstDay: Date
    let calendar: Calendar
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("By Day", bundle: .module)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Chart(days) { day in
                BarMark(
                    x: .value(Text("Date", bundle: .module), Self.slot(day.day)),
                    // Like the donut: money becomes a floating-point number only to draw it.
                    y: .value(Text("Amount", bundle: .module), Double(day.total.minorUnits)),
                    width: .ratio(0.7)
                )
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 2, topTrailingRadius: 2))
                .foregroundStyle(Theme.tint)
                .accessibilityLabel(Text(date(of: day), format: .dateTime.day().month(.wide)))
                .accessibilityValue(Text(verbatim: day.total.formatted()))
            }
            .chartXAxis {
                // `AxisMarks(values:)` with the labeled days would still show all of them.
                AxisMarks { value in
                    if let slot = value.as(String.self), labeledDays.contains(slot) {
                        AxisValueLabel {
                            // Wider than its day, so at the largest text sizes it is cut off without this.
                            Text(verbatim: slot).fixedSize()
                        }
                        .foregroundStyle(Theme.inkSecondary)
                    }
                }
            }
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) {
                    AxisGridLine()
                    AxisValueLabel(format: FloatingPointFormatStyle<Double>.number.notation(.compactName))
                        .foregroundStyle(Theme.inkSecondary)
                }
            }
            .frame(height: dynamicTypeSize.isAccessibilitySize ? 280 : 160)
        }
    }

    /// One day a week, so the labels are also in the same place for the same day of the week.
    /// Every other one at accessibility text sizes, where they need more room.
    private var labeledDays: [String] {
        stride(from: 1, through: days.count, by: dynamicTypeSize.isAccessibilitySize ? 14 : 7).map(Self.slot)
    }

    /// Text, because Swift Charts gives only text a slot of the same width for every value.
    private static func slot(_ day: Int) -> String { String(day) }

    private func date(of day: MonthlyReport.Day) -> Date {
        calendar.date(byAdding: .day, value: day.day - 1, to: firstDay) ?? firstDay
    }
}
