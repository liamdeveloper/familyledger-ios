import LedgerCore
import SwiftUI

/// What is left of the month's income, with a bar that turns orange, then red, as it runs out.
struct MonthHeader: View {
    let summary: MonthSummary
    /// `false` while a month loads: the space is kept but no numbers are shown.
    let hasLoaded: Bool

    private var progress: SpendingProgress? { SpendingProgress(summary) }

    var body: some View {
        VStack(spacing: 0) {
            title
                .font(.subheadline)
                .foregroundStyle(Theme.onHeaderSecondary)
            // Without income there is no "left", only what was spent.
            Text(verbatim: (progress == nil ? summary.expense : summary.net).formatted())
                .font(.largeTitle.bold())
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            if let progress {
                bar(progress)
                    .padding(.top, 14)
                details(progress)
                    .font(.subheadline)
                    .padding(.top, 10)
            }
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(Theme.onHeader)
        .opacity(hasLoaded ? 1 : 0)
        .accessibilityElement(children: .combine)
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 24)
    }

    private var title: Text {
        if progress == nil {
            Text("Spent This Month", bundle: .module)
        } else if summary.net < .zero {
            Text("Overspent This Month", bundle: .module)
        } else {
            Text("Left This Month", bundle: .module)
        }
    }

    private func bar(_ progress: SpendingProgress) -> some View {
        GeometryReader { geometry in
            Capsule()
                .fill(progress.level.color)
                .frame(width: geometry.size.width * CGFloat(min(progress.percent, 100)) / 100)
        }
        .frame(height: 12)
        .background(Theme.headerControl)
        .clipShape(Capsule())
        .animation(.default, value: progress)
        // The text below says the same.
        .accessibilityHidden(true)
    }

    private func details(_ progress: SpendingProgress) -> some View {
        let spent = Text("Spent \(progress.percent)%: \(summary.expense.formatted())", bundle: .module)
        let income = Text("Income: \(summary.income.formatted())", bundle: .module)
        return ViewThatFits(in: .horizontal) {
            HStack {
                spent
                Spacer(minLength: 12)
                income
            }
            VStack(spacing: 2) {
                spent
                income
            }
        }
        .monospacedDigit()
    }
}
