/// Forwards the stream returned by `subscribe`. If it fails and `recover` returns `true`,
/// subscribes again, at most once; any other failure ends the returned stream.
///
/// Only the newest value is buffered: every element is a complete list, so a slow consumer
/// never needs the older ones.
func resubscribingStream<Element: Sendable>(
    _ subscribe: @escaping @Sendable () -> AsyncThrowingStream<Element, any Error>,
    recover: @escaping @Sendable (any Error) async throws -> Bool
) -> AsyncThrowingStream<Element, any Error> {
    AsyncThrowingStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
        let task = Task {
            do {
                do {
                    for try await element in subscribe() { continuation.yield(element) }
                } catch {
                    guard try await recover(error) else { throw error }
                    try Task.checkCancellation()
                    for try await element in subscribe() { continuation.yield(element) }
                }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { _ in task.cancel() }
    }
}
