import LedgerCore
import SwiftUI

/// Income, expense and their difference for one month.
struct ReportView: View {
    @State private var model: ReportModel

    init(repository: any TransactionRepository) {
        _model = State(initialValue: ReportModel(repository: repository))
    }

    var body: some View {
        List {
            if model.hasLoaded && !model.isEmpty {
                ReportTotals(summary: model.summary)
                    .ledgerRow()
            } else {
                placeholder
                    .frame(maxWidth: .infinity)
                    .padding(.top, 24)
                    .ledgerRow()
            }
        }
        .ledgerList()
        .contentMargins(.top, 14, for: .scrollContent)
        .ledgerSurface()
        .tabBarSpace()
        // Keeps the list away from the navigation bar. Where they touch, iOS 26 makes the glass
        // of the month buttons light, which hides their white arrows.
        .padding(.top, 8)
        .ledgerScreen()
        .toolbar {
            MonthBar(
                month: model.month, calendar: model.calendar,
                showPrevious: model.showPreviousMonth, showNext: model.showNextMonth
            )
        }
        .task(id: model.month) { await model.observeTransactions() }
        .onReturn { model.followCurrentMonth() }
    }

    @ViewBuilder
    private var placeholder: some View {
        if model.loadFailed {
            ContentUnavailableView {
                Label {
                    Text("Couldn't Load Transactions", bundle: .module)
                } icon: {
                    Image(systemName: "exclamationmark.triangle")
                }
            }
        } else if model.hasLoaded {
            ContentUnavailableView {
                Label {
                    Text("No Transactions", bundle: .module)
                        // Otherwise it is cut off at the largest text size.
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "chart.pie")
                }
            } description: {
                Text("Transactions you add for this month appear here.", bundle: .module)
            }
        } else {
            ProgressView()
        }
    }
}

/// The card with the three totals of a month.
private struct ReportTotals: View {
    let summary: MonthSummary
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            row(Text("Income", bundle: .module), summary.income, color: Theme.income)
            row(Text("Expense", bundle: .module), summary.expense, color: Theme.ink)
            Divider()
            row(Text("Difference", bundle: .module), summary.net, color: summary.net < .zero ? Theme.negative : Theme.ink)
                .fontWeight(.semibold)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20).fill(Theme.card))
    }

    private func row(_ title: Text, _ amount: Money, color: Color) -> some View {
        // Side by side they don't fit at accessibility text sizes.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            title
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: amount.formatted())
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .foregroundStyle(color)
                // The card offers a row less height than it needs at first, and the amount would
                // shrink to fit.
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    let user = UserID(rawValue: "preview")
    let cash = Wallet(name: "Cash", icon: "cash", initialBalance: .zero)
    let category = LedgerCore.Category(name: "Food", kind: .expense, icon: "food", colorHex: "#FF9500")
    let store = InMemoryLedgerStore(wallets: [cash], categories: [category], transactions: [
        LedgerTransaction(amount: 45_000, kind: .expense, walletId: cash.id, categoryId: category.id, date: .now, createdBy: user),
    ])
    return NavigationStack {
        ReportView(repository: LedgerRepositories.inMemory(store: store).transactions)
            .inlineNavigationTitle()
    }
}
