import Foundation

/// What every new household starts with. Names are stored in the user's language at creation
/// time; after that they are ordinary data the user can rename or archive.
public enum HouseholdDefaults {
    public static func name() -> String {
        String(localized: "My Household", bundle: .module)
    }

    /// One empty cash wallet, so the first transaction can be added right away.
    public static func wallets() -> [Wallet] {
        [Wallet(name: String(localized: "Cash", bundle: .module), icon: "banknote", initialBalance: .zero)]
    }

    /// A fresh set of default categories with new IDs.
    public static func categories() -> [Category] {
        expense.map { make($0, kind: .expense) } + income.map { make($0, kind: .income) }
    }

    private struct Template {
        let name: String
        let icon: String
        let colorHex: String
    }

    private static func make(_ template: Template, kind: TransactionKind) -> Category {
        Category(
            name: template.name,
            kind: kind,
            icon: template.icon,
            colorHex: template.colorHex,
            isDefault: true
        )
    }

    private static var expense: [Template] {
        [
            Template(name: String(localized: "Food & Drink", bundle: .module), icon: "fork.knife", colorHex: "#FF9500"),
            Template(name: String(localized: "Groceries", bundle: .module), icon: "cart", colorHex: "#34C759"),
            Template(name: String(localized: "Transport", bundle: .module), icon: "car", colorHex: "#007AFF"),
            Template(name: String(localized: "Bills & Utilities", bundle: .module), icon: "bolt", colorHex: "#FFCC00"),
            Template(name: String(localized: "Housing", bundle: .module), icon: "house", colorHex: "#AF52DE"),
            Template(name: String(localized: "Health", bundle: .module), icon: "cross.case", colorHex: "#FF3B30"),
            Template(name: String(localized: "Education", bundle: .module), icon: "book", colorHex: "#5856D6"),
            Template(name: String(localized: "Shopping", bundle: .module), icon: "bag", colorHex: "#FF2D55"),
            Template(name: String(localized: "Other Expenses", bundle: .module), icon: "ellipsis.circle", colorHex: "#8E8E93"),
        ]
    }

    private static var income: [Template] {
        [
            Template(name: String(localized: "Salary", bundle: .module), icon: "banknote", colorHex: "#34C759"),
            Template(name: String(localized: "Bonus", bundle: .module), icon: "gift", colorHex: "#FF9500"),
            Template(name: String(localized: "Investment", bundle: .module), icon: "chart.line.uptrend.xyaxis", colorHex: "#007AFF"),
            Template(name: String(localized: "Other Income", bundle: .module), icon: "plus.circle", colorHex: "#8E8E93"),
        ]
    }
}
