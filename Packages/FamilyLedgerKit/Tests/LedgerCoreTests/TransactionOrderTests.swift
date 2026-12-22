import Foundation
import Testing
@testable import LedgerCore

struct TransactionOrderTests {
    private let day = Fixtures.date(2026, 12, 8)

    private func transaction(_ id: String, date: Date, addedAfter seconds: TimeInterval = 0) -> LedgerTransaction {
        LedgerTransaction(
            id: .init(rawValue: id),
            amount: Money(minorUnits: 1_000),
            kind: .expense,
            walletId: Fixtures.cash,
            categoryId: Fixtures.food,
            date: date,
            createdBy: Fixtures.user,
            createdAt: day.addingTimeInterval(seconds)
        )
    }

    @Test func newestDateFirstWhateverWasAddedLast() {
        let older = transaction("a", date: Fixtures.date(2026, 12, 3), addedAfter: 60)
        let newer = transaction("b", date: day)
        #expect([older, newer].sortedNewestFirst().map(\.id) == [newer.id, older.id])
    }

    @Test func sameDateShowsTheLastAddedFirst() {
        let first = transaction("z", date: day, addedAfter: 1)
        let second = transaction("a", date: day, addedAfter: 2)
        #expect([first, second].sortedNewestFirst().map(\.id) == [second.id, first.id])
        #expect([second, first].sortedNewestFirst().map(\.id) == [second.id, first.id])
    }

    @Test func fullTiesKeepOneOrder() {
        let a = transaction("a", date: day)
        let b = transaction("b", date: day)
        #expect([a, b].sortedNewestFirst() == [b, a].sortedNewestFirst())
    }
}
