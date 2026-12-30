import Testing

/// Waits for something that takes a few steps to happen.
@MainActor
func expect(
    within limit: Duration = .seconds(20), _ condition: () -> Bool, sourceLocation: SourceLocation = #_sourceLocation
) async throws {
    let deadline = ContinuousClock.now + limit
    while !condition(), .now < deadline { try await Task.sleep(for: .milliseconds(5)) }
    #expect(condition(), sourceLocation: sourceLocation)
}
