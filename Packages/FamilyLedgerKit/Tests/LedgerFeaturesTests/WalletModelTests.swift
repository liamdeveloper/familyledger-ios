import LedgerCore
import Testing
@testable import LedgerFeatures

@MainActor
struct WalletListModelTests {
    @Test func splitsActiveAndArchivedAndTotalsActiveOnly() async {
        let archived = Wallet(name: "Old", icon: "card", initialBalance: 5_000, isArchived: true)
        let store = InMemoryLedgerStore(wallets: [Sample.cash, Sample.bank, archived])
        let model = WalletListModel(repository: InMemoryWalletRepository(store: store))
        #expect(!model.hasLoaded)

        await observing(model.observe) {
            await waitUntil { model.hasLoaded }
        }

        #expect(model.activeWallets.map(\.name) == ["Cash", "Bank"])
        #expect(model.archivedWallets.map(\.name) == ["Old"])
        #expect(model.totalBalance == 1_100_000)
    }

    @Test func totalIncludesTransactions() async throws {
        let store = InMemoryLedgerStore(wallets: [Sample.cash])
        let model = WalletListModel(repository: InMemoryWalletRepository(store: store))
        let transactions = InMemoryTransactionRepository(store: store)

        await observing(model.observe) {
            await waitUntil { model.hasLoaded }
            try? transactions.add(LedgerTransaction(
                amount: 30_000, kind: .expense, walletId: Sample.cash.id,
                categoryId: .init(rawValue: "food"), date: .now, createdBy: Sample.user
            ))
            await waitUntil { model.totalBalance == 70_000 }
        }
    }

    @Test func totalOfHugeBalancesDoesNotCrash() async {
        let huge = Wallet(name: "Huge", icon: "cash", initialBalance: 4_700_000_000_000_000_000)
        let huge2 = Wallet(name: "Huge 2", icon: "cash", initialBalance: 4_700_000_000_000_000_000)
        let model = WalletListModel(repository: InMemoryWalletRepository(store: InMemoryLedgerStore(wallets: [huge, huge2])))
        await observing(model.observe) {
            await waitUntil { model.hasLoaded }
            #expect(model.totalBalance == Money(minorUnits: .max))
        }
    }

    @Test func archiveAndRestoreUpdateTheList() async {
        let store = InMemoryLedgerStore(wallets: [Sample.cash, Sample.bank])
        let model = WalletListModel(repository: InMemoryWalletRepository(store: store))

        await observing(model.observe) {
            await waitUntil { model.hasLoaded }
            model.setArchived(true, for: Sample.cash)
            await waitUntil { model.archivedWallets.map(\.id) == [Sample.cash.id] }
            #expect(model.totalBalance == 1_000_000)

            let archivedCash = model.archivedWallets[0]
            model.setArchived(false, for: archivedCash)
            await waitUntil { model.archivedWallets.isEmpty }
        }
        #expect(!model.writeFailed)
    }

    @Test func rejectedWriteIsReported() {
        let model = WalletListModel(repository: InMemoryWalletRepository(store: InMemoryLedgerStore()))

        model.setArchived(true, for: Sample.cash)  // Not in the store: the fake throws notFound.

        #expect(model.writeFailed)
    }

    @Test func streamFailureIsReported() async {
        let model = WalletListModel(repository: FailingWalletRepository())

        await model.observe()

        #expect(model.loadFailed)
        #expect(!model.hasLoaded)
    }

    @Test func loadingAgainClearsTheFailure() async {
        let store = InMemoryLedgerStore(wallets: [Sample.cash])
        let model = WalletListModel(repository: RecoveringWalletRepository(store: store))
        await model.observe()
        #expect(model.loadFailed)

        await observing(model.observe) {
            await waitUntil { model.hasLoaded }
        }

        #expect(!model.loadFailed)
        #expect(model.activeWallets.map(\.id) == [Sample.cash.id])
    }
}

@MainActor
struct WalletEditorModelTests {
    let store = InMemoryLedgerStore()
    var repository: InMemoryWalletRepository { InMemoryWalletRepository(store: store) }

    private func storedWallets() async -> [Wallet] {
        var iterator = repository.wallets().makeAsyncIterator()
        return (try? await iterator.next()) ?? []
    }

    @Test func createsWalletWithTrimmedNameAndParsedBalance() async {
        let model = WalletEditorModel(mode: .create, repository: repository)
        model.name = "  Cash  "
        model.icon = "cash"
        model.initialBalanceText = "1.500.000"

        #expect(model.save())

        let wallets = await storedWallets()
        #expect(wallets.count == 1)
        #expect(wallets.first?.name == "Cash")
        #expect(wallets.first?.icon == "cash")
        #expect(wallets.first?.initialBalance == 1_500_000)
        #expect(wallets.first?.transactionsTotal == .zero)
    }

    @Test func newWalletStoresAnIconCode() async {
        let model = WalletEditorModel(mode: .create, repository: repository)
        model.name = "Cash"
        #expect(model.save())
        #expect(await storedWallets().first?.icon == "wallet")
    }

    @Test func editingKeepsAnIconFromANewerApp() async throws {
        let wallet = Wallet(name: "Crypto", icon: "rocket", initialBalance: .zero)
        try repository.add(wallet)
        let model = WalletEditorModel(mode: .edit(wallet), repository: repository)
        model.name = "Coins"
        #expect(model.save())
        #expect(await storedWallets().first?.name == "Coins")
        #expect(await storedWallets().first?.icon == "rocket")
    }

    @Test func savingTwiceAddsOneWallet() async {
        let model = WalletEditorModel(mode: .create, repository: repository)
        model.name = "Cash"

        #expect(model.save())
        #expect(model.save())

        #expect(await storedWallets().count == 1)
    }

    @Test func emptyBalanceMeansZero() async {
        let model = WalletEditorModel(mode: .create, repository: repository)
        model.name = "Cash"

        #expect(model.initialBalance == .zero)
        #expect(model.save())
        #expect(await storedWallets().first?.initialBalance == .zero)
    }

    @Test(arguments: [("", "100"), ("   ", "100"), ("Cash", "abc"), ("Cash", "1.5e3")])
    func invalidFormCannotSave(name: String, balance: String) async {
        let model = WalletEditorModel(mode: .create, repository: repository)
        model.name = name
        model.initialBalanceText = balance

        #expect(!model.canSave)
        #expect(!model.save())
        #expect(await storedWallets().isEmpty)
    }

    @Test func editPrefillsAndKeepsIdentityAndTotal() async throws {
        var cash = Sample.cash
        cash.transactionsTotal = -30_000
        let store = InMemoryLedgerStore(wallets: [cash])
        let repository = InMemoryWalletRepository(store: store)
        let model = WalletEditorModel(mode: .edit(cash), repository: repository)
        #expect(model.name == "Cash")
        #expect(model.initialBalanceText == "100000")
        #expect(!model.isNew)

        model.name = "Wallet"
        model.initialBalanceText = "-50000"
        #expect(model.save())

        var iterator = repository.wallets().makeAsyncIterator()
        let saved = try #require(try await iterator.next()?.first)
        #expect(saved.id == cash.id)
        #expect(saved.name == "Wallet")
        #expect(saved.initialBalance == -50_000)
        #expect(saved.transactionsTotal == -30_000)
        #expect(saved.createdAt == cash.createdAt)
        #expect(saved.balance == -80_000)
    }

    @Test func rejectedWriteReturnsFalse() {
        let model = WalletEditorModel(mode: .edit(Sample.cash), repository: repository)  // Not stored.

        #expect(!model.save())
    }
}
