/// Totals for the transactions of a month.
public struct MonthSummary: Equatable, Sendable {
    public var income: Money
    public var expense: Money

    public var net: Money { income - expense }

    public init(income: Money = .zero, expense: Money = .zero) {
        self.income = income
        self.expense = expense
    }

    public init(_ transactions: [LedgerTransaction]) {
        self.init()
        for transaction in transactions {
            switch transaction.kind {
            case .income: income += transaction.amount
            case .expense: expense += transaction.amount
            }
        }
    }
}
