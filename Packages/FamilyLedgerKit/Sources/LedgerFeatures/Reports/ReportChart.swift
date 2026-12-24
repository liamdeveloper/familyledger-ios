import Charts
import LedgerCore
import SwiftUI

/// One slice of the chart: a top-level category, or all the small ones together.
struct ReportSlice: Identifiable, Equatable {
    enum ID: Hashable {
        case category(LedgerCore.Category.ID?)
        case smaller
    }

    static let maximumCount = 6

    let id: ID
    let category: LedgerCore.Category?
    let total: Money
    let percent: Int

    var name: String {
        id == .smaller ? String(localized: "Smaller Categories", bundle: .module) : category.displayName
    }

    var symbol: String { id == .smaller ? "ellipsis" : category.symbolName }

    /// The combined slice is darker than the gray of "Other Expenses".
    var colorHex: String { id == .smaller ? "#48645F" : category.displayColorHex }

    /// Expects `entries` largest first. If there are too many, the smallest share the last slice.
    static func slices(_ entries: [MonthlyReport.Entry]) -> [ReportSlice] {
        let shown = entries.count > maximumCount ? entries.prefix(maximumCount - 1) : entries[...]
        var slices = shown.map {
            ReportSlice(id: .category($0.id), category: $0.category, total: $0.total, percent: $0.percent)
        }
        let rest = entries.dropFirst(shown.count)
        if !rest.isEmpty {
            slices.append(ReportSlice(
                id: .smaller, category: nil,
                total: rest.reduce(.zero) { $0 + $1.total }, percent: rest.reduce(0) { $0 + $1.percent }
            ))
        }
        return slices
    }
}

/// A donut of the top-level categories. The list below it has the names and all the numbers.
struct ReportChart: View {
    let kind: TransactionKind
    let entries: [MonthlyReport.Entry]
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Part of the radius.
    private static let hole = 0.62
    private static let height: CGFloat = 220
    /// Below this an icon is wider than its slice.
    private static let smallestPercentWithIcon = 5

    var body: some View {
        let slices = ReportSlice.slices(entries)
        VStack(spacing: 12) {
            Chart(slices) { slice in
                SectorMark(
                    // The only place where money becomes a floating-point number: to draw it.
                    angle: .value(Text("Amount", bundle: .module), Double(slice.total.minorUnits)),
                    innerRadius: .ratio(Self.hole),
                    angularInset: 1.5
                )
                .cornerRadius(4)
                .foregroundStyle(Theme.pastel(slice.colorHex))
                // Colors of categories can be the same, so they cannot be told apart by color alone.
                .annotation(position: .overlay) {
                    if slice.percent >= Self.smallestPercentWithIcon {
                        Image(systemName: slice.symbol)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Theme.onLight)
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityLabel(Text(verbatim: slice.name))
                .accessibilityValue(Text(verbatim: "\(ReportPercent.text(slice.percent)), \(slice.total.formatted())"))
            }
            .frame(height: Self.height)
            .overlay {
                // Too small for accessibility text sizes, and the card above has the same number.
                if !dynamicTypeSize.isAccessibilitySize { center }
            }
            if let smaller = slices.last, smaller.id == .smaller {
                HStack(spacing: 8) {
                    CategoryIcon(symbol: smaller.symbol, colorHex: smaller.colorHex, size: 24)
                    Text("Smaller Categories: \(ReportPercent.text(smaller.percent))", bundle: .module)
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkSecondary)
                }
                // The slice says the same.
                .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var center: some View {
        VStack(spacing: 2) {
            Text(verbatim: kind.title)
                .font(.caption)
                .foregroundStyle(Theme.inkSecondary)
            Text(verbatim: entries.reduce(.zero) { $0 + $1.total }.formatted())
                .font(.headline)
                .monospacedDigit()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.4)
        .frame(width: Self.height * Self.hole * 0.85)
        .accessibilityHidden(true)
    }
}

enum ReportPercent {
    /// An entry always has some money, so one that rounds to 0 is "<1%".
    static func text(_ percent: Int) -> String {
        percent == 0
            ? String(localized: "<\(1.formatted(.percent))", bundle: .module)
            : percent.formatted(.percent)
    }
}
