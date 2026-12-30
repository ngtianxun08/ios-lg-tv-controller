/// A WebSocket that carries text. The app uses `NetworkSocket`, tests use their own.
protocol MessageSocket: Sendable {
    /// Incoming messages, for one reader. Ends when the connection closes.
    var messages: AsyncStream<String> { get }
    func send(_ text: String) async throws
    /// Returns once the TV has answered.
    func ping() async throws
    func close()
}

/// Runs an operation, but gives up after a while. The operation has to react to cancellation.
func withTimeout<Result: Sendable>(
    _ limit: Duration, _ operation: @escaping @Sendable () async throws -> Result
) async throws -> Result {
    try await withThrowingTaskGroup(of: Result.self) { group in
        group.addTask(operation: operation)
        group.addTask {
            try await Task.sleep(for: limit)
            throw SSAPError.timedOut
        }
        defer { group.cancelAll() }
        return try await group.next()!
    }
}
