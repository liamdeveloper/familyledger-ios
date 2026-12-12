import Foundation
@testable import LedgerCore

enum Fixtures {
    static let user = UserID(rawValue: "user-1")
    static let cash = Wallet.ID(rawValue: "cash")
    static let bank = Wallet.ID(rawValue: "bank")
    static let food = Category.ID(rawValue: "food")
    static let salary = Category.ID(rawValue: "salary")

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .gmt
        return calendar
    }

    static func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .distantPast
    }

    static func transaction(
        id: String = "tx",
        amount: Money,
        kind: TransactionKind = .expense,
        wallet: Wallet.ID = cash,
        date: Date = date(2026, 12, 14)
    ) -> LedgerTransaction {
        LedgerTransaction(
            id: .init(rawValue: id),
            amount: amount,
            kind: kind,
            walletId: wallet,
            categoryId: kind == .income ? salary : food,
            date: date,
            createdBy: user,
            createdAt: date,
            updatedAt: date
        )
    }
}
