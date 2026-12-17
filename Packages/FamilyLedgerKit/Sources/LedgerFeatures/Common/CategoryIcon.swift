import LedgerCore
import SwiftUI

/// A category's symbol on a circle of its color. Used in category and transaction lists.
struct CategoryIcon: View {
    let icon: String
    let colorHex: String
    let size: CGFloat

    init(icon: String, colorHex: String, size: CGFloat = 32) {
        self.icon = icon
        self.colorHex = colorHex
        self.size = size
    }

    init(_ category: LedgerCore.Category, size: CGFloat = 32) {
        self.init(icon: category.icon, colorHex: category.colorHex, size: size)
    }

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Circle().fill(Color(hex: colorHex)))
            .accessibilityHidden(true)
    }
}

extension TransactionKind {
    /// Expense first: it is what people record most often.
    static let displayOrder: [TransactionKind] = [.expense, .income]

    var title: String {
        switch self {
        case .expense: String(localized: "Expense", bundle: .module)
        case .income: String(localized: "Income", bundle: .module)
        }
    }
}
