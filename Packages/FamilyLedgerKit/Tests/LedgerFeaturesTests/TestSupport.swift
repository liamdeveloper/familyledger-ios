import Foundation
import LedgerCore
import Synchronization
import Testing

struct TestError: Error {}

/// Waits until `condition` holds, for models that update from a stream in another task.
/// Records an issue instead of hanging when it never does.
@MainActor
func waitUntil(
    _ condition: @MainActor () -> Bool,
    sourceLocation: SourceLocation = #_sourceLocation
) async {
    for _ in 0..<200 {
        if condition() { return }
        try? await Task.sleep(for: .milliseconds(10))
    }
    Issue.record("Condition not met within 2 seconds", sourceLocation: sourceLocation)
}

/// Starts `observe` in a task that is cancelled when the test ends.
@MainActor
func observing(_ observe: @escaping @MainActor () async -> Void, during body: () async throws -> Void) async rethrows {
    let task = Task { await observe() }
    defer { task.cancel() }
    try await body()
}

enum Sample {
    static let user = UserID(rawValue: "user-1")

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .gmt
        return calendar
    }

    static func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)) ?? .distantPast
    }

    static let cash = Wallet(id: .init(rawValue: "cash"), name: "Cash", icon: "cash", initialBalance: 100_000, createdAt: date(2026, 1, 1))
    static let bank = Wallet(id: .init(rawValue: "bank"), name: "Bank", icon: "bank", initialBalance: 1_000_000, createdAt: date(2026, 1, 2))
}

/// Decides which subscriptions fail: the first `failures` ones do.
final class FailingFirst: Sendable {
    private let remaining: Mutex<Int>

    init(_ failures: Int = 1) { remaining = Mutex(failures) }

    func stream<Element>(
        _ makeStream: () -> AsyncThrowingStream<Element, any Error>
    ) -> AsyncThrowingStream<Element, any Error> {
        let fails = remaining.withLock { remaining in
            defer { remaining = max(remaining - 1, 0) }
            return remaining > 0
        }
        return fails ? AsyncThrowingStream { $0.finish(throwing: TestError()) } : makeStream()
    }
}

/// Fails to load the first time, then works like the fake over `store`.
struct RecoveringWalletRepository: WalletRepository {
    let store: InMemoryLedgerStore
    let failing = FailingFirst()

    func wallets() -> AsyncThrowingStream<[Wallet], any Error> {
        failing.stream { InMemoryWalletRepository(store: store).wallets() }
    }

    func add(_ wallet: Wallet) throws { throw TestError() }
    func update(_ wallet: Wallet) throws { throw TestError() }
}

/// Fails to load the first time, then works like the fake over `store`.
struct RecoveringCategoryRepository: CategoryRepository {
    let store: InMemoryLedgerStore
    let failing = FailingFirst()

    func categories() -> AsyncThrowingStream<[LedgerCore.Category], any Error> {
        failing.stream { InMemoryCategoryRepository(store: store).categories() }
    }

    func add(_ category: LedgerCore.Category) throws { throw TestError() }
    func update(_ category: LedgerCore.Category) throws { throw TestError() }
}

/// Transaction streams the test feeds itself, to send a value or an error at an exact moment.
final class ManualTransactionRepository: TransactionRepository {
    private typealias Continuation = AsyncThrowingStream<[LedgerTransaction], any Error>.Continuation
    private let continuations = Mutex<[MonthKey: Continuation]>([:])

    func transactions(in month: MonthKey) -> AsyncThrowingStream<[LedgerTransaction], any Error> {
        let (stream, continuation) = AsyncThrowingStream<[LedgerTransaction], any Error>.makeStream()
        continuations.withLock { $0[month] = continuation }
        return stream
    }

    func isObserved(_ month: MonthKey) -> Bool {
        continuations.withLock { $0[month] != nil }
    }

    func send(_ transactions: [LedgerTransaction], in month: MonthKey) {
        _ = continuations.withLock { $0[month]?.yield(transactions) }
    }

    func finish(_ month: MonthKey, throwing error: (any Error)? = nil) {
        continuations.withLock { $0[month]?.finish(throwing: error) }
    }

    func add(_ transaction: LedgerTransaction) throws { throw TestError() }
    func update(_ transaction: LedgerTransaction, replacing old: LedgerTransaction) throws { throw TestError() }
    func delete(_ transaction: LedgerTransaction) throws { throw TestError() }
}

/// A stream the test feeds itself, to send a value or an error at an exact moment.
final class ManualStream<Element: Sendable>: Sendable {
    private let continuation = Mutex<AsyncThrowingStream<Element, any Error>.Continuation?>(nil)

    var isObserved: Bool { continuation.withLock { $0 != nil } }

    func make() -> AsyncThrowingStream<Element, any Error> {
        let (stream, continuation) = AsyncThrowingStream<Element, any Error>.makeStream()
        self.continuation.withLock { $0 = continuation }
        return stream
    }

    func send(_ element: Element) { _ = continuation.withLock { $0?.yield(element) } }
    func fail() { continuation.withLock { $0?.finish(throwing: TestError()) } }
}

struct ManualBudgetRepository: BudgetRepository {
    let stream = ManualStream<[Budget]>()

    func budgets() -> AsyncThrowingStream<[Budget], any Error> { stream.make() }
    func save(_ budget: Budget) throws { throw TestError() }
}

struct ManualCategoryRepository: CategoryRepository {
    let stream = ManualStream<[LedgerCore.Category]>()

    func categories() -> AsyncThrowingStream<[LedgerCore.Category], any Error> { stream.make() }
    func add(_ category: LedgerCore.Category) throws { throw TestError() }
    func update(_ category: LedgerCore.Category) throws { throw TestError() }
}

/// A wallet repository whose stream fails at once.
struct FailingWalletRepository: WalletRepository {
    func wallets() -> AsyncThrowingStream<[Wallet], any Error> {
        AsyncThrowingStream { $0.finish(throwing: TestError()) }
    }

    func add(_ wallet: Wallet) throws { throw TestError() }
    func update(_ wallet: Wallet) throws { throw TestError() }
}
