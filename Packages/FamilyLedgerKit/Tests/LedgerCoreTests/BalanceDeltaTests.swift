import Testing
@testable import LedgerCore

struct BalanceDeltaTests {
    typealias F = Fixtures

    @Test func signedAmount() {
        #expect(BalanceDelta.signedAmount(of: F.transaction(amount: 100, kind: .income)) == 100)
        #expect(BalanceDelta.signedAmount(of: F.transaction(amount: 100, kind: .expense)) == -100)
    }

    @Test func createIncome() {
        let tx = F.transaction(amount: 500, kind: .income)
        #expect(BalanceDelta.changes(from: nil, to: tx) == [F.cash: 500])
    }

    @Test func createExpense() {
        let tx = F.transaction(amount: 500, kind: .expense)
        #expect(BalanceDelta.changes(from: nil, to: tx) == [F.cash: -500])
    }

    @Test func deleteReversesTheTransaction() {
        #expect(BalanceDelta.changes(from: F.transaction(amount: 500, kind: .expense), to: nil) == [F.cash: 500])
        #expect(BalanceDelta.changes(from: F.transaction(amount: 500, kind: .income), to: nil) == [F.cash: -500])
    }

    @Test func editAmountAppliesTheDifference() {
        let old = F.transaction(amount: 500, kind: .expense)
        let new = F.transaction(amount: 800, kind: .expense)
        #expect(BalanceDelta.changes(from: old, to: new) == [F.cash: -300])
    }

    @Test func flippingKindMovesTwiceTheAmount() {
        let old = F.transaction(amount: 100, kind: .income)
        let new = F.transaction(amount: 100, kind: .expense)
        #expect(BalanceDelta.changes(from: old, to: new) == [F.cash: -200])
    }

    @Test func movingWalletRefundsOldAndChargesNew() {
        let old = F.transaction(amount: 500, kind: .expense, wallet: F.cash)
        let new = F.transaction(amount: 500, kind: .expense, wallet: F.bank)
        #expect(BalanceDelta.changes(from: old, to: new) == [F.cash: 500, F.bank: -500])
    }

    @Test func movingWalletAndChangingAmount() {
        let old = F.transaction(amount: 500, kind: .expense, wallet: F.cash)
        let new = F.transaction(amount: 700, kind: .income, wallet: F.bank)
        #expect(BalanceDelta.changes(from: old, to: new) == [F.cash: 500, F.bank: 700])
    }

    @Test func editWithoutMoneyChangeIsEmpty() {
        let old = F.transaction(amount: 500)
        var new = old
        new.note = "Lunch"
        new.date = F.date(2026, 12, 15)
        #expect(BalanceDelta.changes(from: old, to: new).isEmpty)
    }

    @Test func nothingToNothingIsEmpty() {
        #expect(BalanceDelta.changes(from: nil, to: nil).isEmpty)
    }
}
