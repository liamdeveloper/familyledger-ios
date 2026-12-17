import Foundation
import LedgerCore

/// The transactions of one day, as shown in one list section.
struct TransactionDayGroup: Identifiable, Equatable {
    /// Start of the day in the ledger calendar.
    let day: Date
    /// Newest first, as the repository delivers them.
    let transactions: [LedgerTransaction]

    var id: Date { day }

    /// Income minus expense for the day.
    var net: Money { transactions.reduce(.zero) { $0 + BalanceDelta.signedAmount(of: $1) } }

    /// Groups `transactions` by calendar day, keeping their order. Expects them sorted newest
    /// first, so the groups come out newest day first.
    static func groups(_ transactions: [LedgerTransaction], calendar: Calendar) -> [TransactionDayGroup] {
        var groups: [TransactionDayGroup] = []
        for transaction in transactions {
            let day = calendar.startOfDay(for: transaction.date)
            if let last = groups.last, last.day == day {
                groups[groups.count - 1] = TransactionDayGroup(day: day, transactions: last.transactions + [transaction])
            } else {
                groups.append(TransactionDayGroup(day: day, transactions: [transaction]))
            }
        }
        return groups
    }
}

/// Totals for the transactions of a month.
struct MonthSummary: Equatable {
    var income: Money = .zero
    var expense: Money = .zero

    var net: Money { income - expense }

    init(income: Money = .zero, expense: Money = .zero) {
        self.income = income
        self.expense = expense
    }

    init(_ transactions: [LedgerTransaction]) {
        for transaction in transactions {
            switch transaction.kind {
            case .income: income += transaction.amount
            case .expense: expense += transaction.amount
            }
        }
    }
}

extension MonthKey {
    /// Noon on the first day of the month, for formatting the month's name.
    func firstDay(in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: 1, hour: 12)) ?? .distantPast
    }
}
