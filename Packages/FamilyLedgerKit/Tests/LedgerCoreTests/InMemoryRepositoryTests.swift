import Testing
@testable import LedgerCore

struct InMemoryRepositoryTests {
    typealias F = Fixtures

    let store: InMemoryLedgerStore
    let wallets: InMemoryWalletRepository
    let transactions: InMemoryTransactionRepository
    let december = MonthKey(date: Fixtures.date(2026, 12, 1), calendar: Fixtures.calendar)

    init() {
        store = InMemoryLedgerStore(
            wallets: [
                Wallet(id: F.cash, name: "Cash", icon: "cash", initialBalance: 1_000),
                Wallet(id: F.bank, name: "Bank", icon: "bank", initialBalance: 5_000),
            ],
            calendar: F.calendar
        )
        wallets = InMemoryWalletRepository(store: store)
        transactions = InMemoryTransactionRepository(store: store)
    }

    private func currentWallets() async throws -> [Wallet.ID: Wallet] {
        var iterator = wallets.wallets().makeAsyncIterator()
        let list = try await iterator.next() ?? []
        return Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
    }

    @Test func transactionWritesKeepBalancesInSync() async throws {
        let expense = F.transaction(id: "a", amount: 300, kind: .expense, wallet: F.cash)
        try transactions.add(expense)
        #expect(try await currentWallets()[F.cash]?.balance == 700)

        var moved = expense
        moved.walletId = F.bank
        moved.amount = 400
        try transactions.update(moved, replacing: expense)
        var balances = try await currentWallets()
        #expect(balances[F.cash]?.balance == 1_000)
        #expect(balances[F.bank]?.balance == 4_600)

        try transactions.delete(moved)
        balances = try await currentWallets()
        #expect(balances[F.bank]?.balance == 5_000)
    }

    @Test func walletUpdateNeverOverwritesTransactionsTotal() async throws {
        try transactions.add(F.transaction(amount: 300, kind: .expense, wallet: F.cash))
        var cash = try #require(try await currentWallets()[F.cash])

        cash.transactionsTotal = .zero   // stale copy must not reset the total
        cash.initialBalance = 2_000
        try wallets.update(cash)

        #expect(try await currentWallets()[F.cash]?.balance == 1_700)
    }

    @Test func rejectsNonPositiveAmount() {
        #expect(throws: LedgerError.nonPositiveAmount) {
            try transactions.add(F.transaction(amount: 0))
        }
    }

    @Test func rejectsUnknownWalletWithoutChangingAnything() async throws {
        let unknown = Wallet.ID(rawValue: "missing")
        #expect(throws: LedgerError.notFound) {
            try transactions.add(F.transaction(amount: 100, wallet: unknown))
        }
        var iterator = transactions.transactions(in: december).makeAsyncIterator()
        #expect(try await iterator.next()?.isEmpty == true)
    }

    @Test func streamFiltersByMonthAndEmitsChanges() async throws {
        var iterator = transactions.transactions(in: december).makeAsyncIterator()
        #expect(try await iterator.next()?.isEmpty == true)

        try transactions.add(F.transaction(id: "nov", amount: 100, date: F.date(2026, 11, 30)))
        #expect(try await iterator.next()?.isEmpty == true)

        try transactions.add(F.transaction(id: "early", amount: 100, date: F.date(2026, 12, 1)))
        try transactions.add(F.transaction(id: "late", amount: 100, date: F.date(2026, 12, 20)))
        _ = try await iterator.next()
        let ids = try await iterator.next()?.map(\.id.rawValue)
        #expect(ids == ["late", "early"])
    }

    @Test func savingABudgetCreatesItOrReplacesTheOneOfThatMonth() async throws {
        let budgets = InMemoryBudgetRepository(store: store)
        var iterator = budgets.budgets().makeAsyncIterator()
        #expect(try await iterator.next()?.isEmpty == true)

        let first = Budget(categoryId: F.food, month: december, limit: 100)
        try budgets.save(first)
        #expect(try await iterator.next() == [first])

        let second = Budget(categoryId: F.food, month: december, limit: 100, isRemoved: true)
        try budgets.save(second)
        #expect(try await iterator.next() == [second])

        try budgets.save(Budget(categoryId: F.food, month: december.next, limit: 300))
        #expect(try await iterator.next()?.count == 2)
    }

    @Test(arguments: [0, -1] as [Money])
    func rejectsNonPositiveLimit(limit: Money) {
        #expect(throws: LedgerError.nonPositiveAmount) {
            try InMemoryBudgetRepository(store: store).save(Budget(categoryId: F.food, month: december, limit: limit))
        }
    }

    /// Like the security rules: only recording an occurrence sets `lastOccurrence`.
    @Test func aNewRecurringRuleHasRecordedNothing() async throws {
        let rules = InMemoryRecurringRuleRepository(store: store)
        var iterator = rules.rules().makeAsyncIterator()
        #expect(try await iterator.next()?.isEmpty == true)

        try rules.add(recurringRule(amount: 100))
        let stored = try #require(try await iterator.next()?.first)
        #expect(stored.id.rawValue == "rent")
        #expect(stored.lastOccurrence == nil)
    }

    @Test(arguments: [0, -1] as [Money])
    func rejectsNonPositiveRecurringAmount(amount: Money) {
        #expect(throws: LedgerError.nonPositiveAmount) {
            try InMemoryRecurringRuleRepository(store: store).add(recurringRule(amount: amount))
        }
    }

    /// Like Firestore: only what differs is written, so another device's change stays.
    @Test func anEditedRuleKeepsWhatWasNotChanged() async throws {
        let rules = InMemoryRecurringRuleRepository(store: store)
        let opened = recurringRule(amount: 100)
        try rules.add(opened)
        var fromAnotherDevice = opened
        fromAnotherDevice.note = "Flat"
        try rules.update(fromAnotherDevice, replacing: opened)
        try rules.stop(opened.id, at: F.date(2027, 1, 2))

        var edited = opened
        edited.amount = 200
        edited.updatedAt = F.date(2027, 1, 3)
        try rules.update(edited, replacing: opened)

        var iterator = rules.rules().makeAsyncIterator()
        let stored = try #require(try await iterator.next()?.first)
        #expect(stored.amount == 200)
        #expect(stored.note == "Flat")
        #expect(stored.isArchived)
        #expect(stored.updatedAt == F.date(2027, 1, 3))
    }

    /// A category belongs to one kind, so the later edit brings its own kind along.
    @Test func editsOfTwoDevicesNeverMixAKindWithAnotherCategory() async throws {
        let rules = InMemoryRecurringRuleRepository(store: store)
        let opened = recurringRule(amount: 100)
        try rules.add(opened)
        var income = opened
        income.kind = .income
        income.categoryId = .init(rawValue: "salary")
        try rules.update(income, replacing: opened)

        // This device was offline and has not seen that.
        var otherCategory = opened
        otherCategory.categoryId = .init(rawValue: "lunch")
        try rules.update(otherCategory, replacing: opened)

        var iterator = rules.rules().makeAsyncIterator()
        let stored = try #require(try await iterator.next()?.first)
        #expect(stored.kind == .expense)
        #expect(stored.categoryId.rawValue == "lunch")
    }

    @Test func recordingAnOccurrenceWritesAllThree() async throws {
        let rules = InMemoryRecurringRuleRepository(store: store)
        let rule = recurringRule(amount: 100)
        try rules.add(rule)
        try rules.record(rule.startDay, of: rule, createdBy: F.user, at: F.date(2027, 1, 5))

        #expect(try await currentWallets()[F.cash]?.balance == 900)
        var months = transactions.transactions(in: rule.startDay.month).makeAsyncIterator()
        let recorded = try #require(try await months.next()?.first)
        #expect(recorded == rule.transaction(on: rule.startDay, createdBy: F.user, at: F.date(2027, 1, 5), calendar: F.calendar))
        var iterator = rules.rules().makeAsyncIterator()
        let stored = try #require(try await iterator.next()?.first)
        #expect(stored.lastOccurrence == rule.startDay)
        // Recording is not an edit.
        #expect(stored.updatedAt == rule.updatedAt)
    }

    /// Like the security rules: also when its transaction was deleted, and for an earlier day.
    @Test func anOccurrenceIsNeverRecordedAgain() async throws {
        let rules = InMemoryRecurringRuleRepository(store: store)
        let rule = recurringRule(amount: 100)
        try rules.add(rule)
        let next = rule.startDay.adding(days: 1)
        try rules.record(next, of: rule, createdBy: F.user, at: F.date(2027, 1, 5))
        try transactions.delete(rule.transaction(on: next, createdBy: F.user, at: F.date(2027, 1, 5), calendar: F.calendar))

        for day in [next, rule.startDay] {
            #expect(throws: LedgerError.alreadyRecorded) {
                try rules.record(day, of: rule, createdBy: F.user, at: F.date(2027, 1, 6))
            }
        }
        #expect(try await currentWallets()[F.cash]?.balance == 1_000)
    }

    @Test func editingOrStoppingARuleThatDoesNotExistFails() {
        let rules = InMemoryRecurringRuleRepository(store: store)
        let rule = recurringRule(amount: 100)
        #expect(throws: LedgerError.notFound) { try rules.update(rule, replacing: rule) }
        #expect(throws: LedgerError.notFound) { try rules.stop(rule.id, at: .now) }
        #expect(throws: LedgerError.nonPositiveAmount) { try rules.update(recurringRule(amount: 0), replacing: rule) }
    }

    private func recurringRule(amount: Money) -> RecurringRule {
        let day = DayKey(date: F.date(2026, 12, 31), calendar: F.calendar)
        return RecurringRule(
            id: .init(rawValue: "rent"), amount: amount, kind: .expense, walletId: F.cash, categoryId: F.food,
            frequency: .monthly, startDay: day, lastOccurrence: day, createdBy: F.user
        )
    }
}
