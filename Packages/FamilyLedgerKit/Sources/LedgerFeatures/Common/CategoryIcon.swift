import LedgerCore
import SwiftUI

/// A symbol on a circle of a softened color. Used for categories, wallets and form rows.
struct CategoryIcon: View {
    let icon: String
    let colorHex: String
    let size: CGFloat

    init(icon: String, colorHex: String, size: CGFloat = 32) {
        self.icon = icon
        self.colorHex = colorHex
        self.size = size
    }

    init(_ wallet: Wallet, size: CGFloat = 32) {
        self.init(icon: wallet.icon, colorHex: Self.walletColors[wallet.icon] ?? "#34C759", size: size)
    }

    /// Wallets store no color, so each icon has a fixed one.
    private static let walletColors = [
        "wallet.bifold": "#FF9500", "banknote": "#34C759", "creditcard": "#FF2D55",
        "building.columns": "#007AFF", "dollarsign.circle": "#FFCC00",
        "chart.line.uptrend.xyaxis": "#5856D6", "bag": "#FF2D55", "cart": "#34C759",
        "house": "#AF52DE", "car": "#007AFF", "gift": "#FF9500", "person.2": "#00C7BE",
    ]

    init(_ category: LedgerCore.Category, size: CGFloat = 32) {
        self.init(icon: category.icon, colorHex: category.colorHex, size: size)
    }

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(Theme.onLight)
            .frame(width: size, height: size)
            .background(Circle().fill(Theme.pastel(colorHex)))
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
