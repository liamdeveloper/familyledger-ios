import Foundation
import LedgerCore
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

    static let cash = Wallet(id: .init(rawValue: "cash"), name: "Cash", icon: "banknote", initialBalance: 100_000, createdAt: date(2026, 1, 1))
    static let bank = Wallet(id: .init(rawValue: "bank"), name: "Bank", icon: "building.columns", initialBalance: 1_000_000, createdAt: date(2026, 1, 2))
}

/// A wallet repository whose stream fails at once.
struct FailingWalletRepository: WalletRepository {
    func wallets() -> AsyncThrowingStream<[Wallet], any Error> {
        AsyncThrowingStream { $0.finish(throwing: TestError()) }
    }

    func add(_ wallet: Wallet) throws { throw TestError() }
    func update(_ wallet: Wallet) throws { throw TestError() }
}
