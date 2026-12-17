import Synchronization
import Testing
@testable import LedgerData

struct ResubscribingStreamTests {
    struct Denied: Error {}

    /// Hands out one scripted stream per subscription and counts them.
    final class Source: Sendable {
        private let subscriptions = Mutex(0)
        private let failures: Int

        /// - Parameter failures: How many of the first subscriptions fail with `Denied`.
        init(failures: Int) { self.failures = failures }

        var subscriptionCount: Int { subscriptions.withLock { $0 } }

        func subscribe() -> AsyncThrowingStream<Int, any Error> {
            let number = subscriptions.withLock { count in
                count += 1
                return count
            }
            return AsyncThrowingStream { continuation in
                if number <= failures {
                    continuation.finish(throwing: Denied())
                } else {
                    continuation.yield(number)
                    continuation.finish()
                }
            }
        }
    }

    private func values(from source: Source, recovers: Bool) async throws -> [Int] {
        var values: [Int] = []
        for try await value in resubscribingStream(source.subscribe, recover: { _ in recovers }) {
            values.append(value)
        }
        return values
    }

    @Test func subscribesAgainAfterARecoverableFailure() async throws {
        let source = Source(failures: 1)
        #expect(try await values(from: source, recovers: true) == [2])
    }

    @Test func secondFailureEndsTheStream() async {
        let source = Source(failures: 2)
        await #expect(throws: Denied.self) { try await values(from: source, recovers: true) }
        #expect(source.subscriptionCount == 2)
    }

    @Test func otherFailuresAreNotRetried() async {
        let source = Source(failures: 1)
        await #expect(throws: Denied.self) { try await values(from: source, recovers: false) }
        #expect(source.subscriptionCount == 1)
    }

    @Test(.timeLimit(.minutes(1)))
    func cancellingTheConsumerEndsTheSubscription() async {
        let (ended, endedContinuation) = AsyncStream<Void>.makeStream()
        let stream = resubscribingStream({
            AsyncThrowingStream<Int, any Error> { continuation in
                continuation.onTermination = { _ in endedContinuation.finish() }
                continuation.yield(1)
            }
        }, recover: { _ in false })

        let consumer = Task { for try await _ in stream {} }
        consumer.cancel()

        // Returns only when the inner subscription is terminated; otherwise the time limit fails it.
        for await _ in ended {}
    }
}
