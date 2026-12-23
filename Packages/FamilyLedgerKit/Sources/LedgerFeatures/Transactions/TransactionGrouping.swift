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
