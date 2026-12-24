import LedgerCore
import SwiftUI

/// The categories of a month as list rows. A parent opens to show its children.
struct ReportCategoryRows: View {
    let entries: [MonthlyReport.Entry]
    @Binding var expanded: Set<LedgerCore.Category.ID>

    var body: some View {
        ForEach(entries) { entry in
            if let id = entry.id, !entry.children.isEmpty {
                parent(entry, id: id)
            } else {
                ReportCategoryRow(category: entry.category, total: entry.total, percent: entry.percent)
                    .accessibilityElement(children: .combine)
                    .ledgerRow()
            }
        }
    }

    @ViewBuilder
    private func parent(_ entry: MonthlyReport.Entry, id: LedgerCore.Category.ID) -> some View {
        let isExpanded = expanded.contains(id)
        Button {
            withAnimation { expanded.formSymmetricDifference([id]) }
        } label: {
            ReportCategoryRow(category: entry.category, total: entry.total, percent: entry.percent, isExpanded: isExpanded)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(isExpanded ? Text("Expanded", bundle: .module) : Text("Collapsed", bundle: .module))
        .ledgerRow()

        if isExpanded {
            ForEach(entry.children) { child in
                ReportCategoryRow(category: child.category, total: child.total, isChild: true)
                    .accessibilityElement(children: .combine)
                    .ledgerRow()
            }
            if entry.direct > .zero {
                ReportCategoryRow(
                    category: entry.category, title: String(localized: "No Subcategory", bundle: .module),
                    total: entry.direct, isChild: true
                )
                .accessibilityElement(children: .combine)
                .ledgerRow()
            }
        }
    }
}

private struct ReportCategoryRow: View {
    let category: LedgerCore.Category?
    var title: String?
    let total: Money
    var percent: Int?
    var isChild = false
    /// `nil` for a row that does not open.
    var isExpanded: Bool?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: 8) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    label
                    amounts(alignment: .leading)
                        .padding(.leading, CategoryLabel.textInset(isChild: isChild))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                label
                amounts(alignment: .trailing)
            }
            // Keeps its space in rows that do not open, so all amounts end at the same edge.
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.inkSecondary)
                .rotationEffect(.degrees(isExpanded == true ? 90 : 0))
                .opacity(isExpanded == nil ? 0 : 1)
                .accessibilityHidden(true)
        }
    }

    private var label: some View {
        CategoryLabel(category: category, isChild: isChild, title: title)
    }

    private func amounts(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(verbatim: total.formatted())
                .fontWeight(isChild ? .regular : .semibold)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            if let percent {
                Text(verbatim: ReportPercent.text(percent))
                    .font(.caption)
                    .foregroundStyle(Theme.inkSecondary)
            }
        }
    }
}
