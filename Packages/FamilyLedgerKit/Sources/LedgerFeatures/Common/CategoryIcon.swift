import LedgerCore
import SwiftUI

/// A symbol on a circle of a softened color. Used for categories, wallets and form rows.
struct CategoryIcon: View {
    /// SF Symbol name.
    let symbol: String
    let colorHex: String
    let size: CGFloat

    init(symbol: String, colorHex: String, size: CGFloat = 32) {
        self.symbol = symbol
        self.colorHex = colorHex
        self.size = size
    }

    /// - Parameter iconCode: The code stored with a wallet or category.
    init(iconCode: String, colorHex: String, size: CGFloat = 32) {
        self.init(symbol: IconCode.symbolName(for: iconCode), colorHex: colorHex, size: size)
    }

    init(_ wallet: Wallet, size: CGFloat = 32) {
        let color = IconCode(rawValue: wallet.icon).flatMap { Self.walletColors[$0] }
        self.init(iconCode: wallet.icon, colorHex: color ?? "#34C759", size: size)
    }

    /// Wallets store no color, so each icon has a fixed one.
    private static let walletColors: [IconCode: String] = [
        .wallet: "#FF9500", .cash: "#34C759", .card: "#FF2D55",
        .bank: "#007AFF", .coin: "#FFCC00",
        .chart: "#5856D6", .bag: "#FF2D55", .cart: "#34C759",
        .house: "#AF52DE", .car: "#007AFF", .gift: "#FF9500", .people: "#00C7BE",
    ]

    init(_ category: LedgerCore.Category?, size: CGFloat = 32) {
        self.init(symbol: category.symbolName, colorHex: category.displayColorHex, size: size)
    }

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(Theme.onLight)
            .frame(width: size, height: size)
            .background(Circle().fill(Theme.pastel(colorHex)))
            .accessibilityHidden(true)
    }
}

/// How a category looks. `nil` is one that a transaction refers to but that is not stored.
extension LedgerCore.Category? {
    var displayName: String { self?.name ?? String(localized: "Unknown Category", bundle: .module) }
    var symbolName: String { map { IconCode.symbolName(for: $0.icon) } ?? "questionmark" }
    var displayColorHex: String { self?.colorHex ?? "#8E8E93" }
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
