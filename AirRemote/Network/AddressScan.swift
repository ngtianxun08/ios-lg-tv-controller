import Foundation
import Network

/// Finds TVs by trying every address on the local network.
struct AddressScan: Sendable {
    /// Returns whether something answers at an address. Calls `onStart` once the system has begun to ask.
    typealias Probe = @Sendable (_ host: String, _ onStart: @escaping @Sendable () -> Void) async throws -> Bool

    let connector: TVConnector
    var probe: Probe = Self.isListening

    /// Few enough at a time that home routers don't start dropping connections.
    private static let parallelChecks = 48

    /// Tries every address once and calls `found` for each TV.
    /// - Throws: `ConnectionError.localNetworkDenied` if iOS doesn't let the app use the network.
    func run(found: @escaping @Sendable (FoundTV) async -> Void) async throws {
        let hosts = LocalNetwork.current.flatMap(\.candidates).map(\.description)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for (index, host) in hosts.enumerated() {
                if index >= Self.parallelChecks { _ = try await group.next() }
                // The connection to the TV that was just chosen shouldn't have to wait for the rest.
                try Task.checkCancellation()

                let (hasStarted, start) = AsyncStream.makeStream(of: Void.self)
                group.addTask {
                    defer { start.finish() }
                    if let tv = try await check(host, onStart: { start.finish() }) { await found(tv) }
                }
                // The system works through connections one by one. Starting many at once on a
                // slow or busy phone leaves what the TV answers waiting in line behind them.
                for await _ in hasStarted {}
            }
            try await group.waitForAll()
        }
    }

    /// Looks for a TV that is no longer at its last address.
    func host(of tv: SavedTV) async -> String? {
        guard let uuid = tv.uuid else { return nil }
        let (hosts, result) = AsyncStream.makeStream(of: String.self)
        let scan = Task {
            try? await run { if $0.uuid == uuid { result.yield($0.host) } }
            result.finish()
        }
        defer { scan.cancel() }
        for await host in hosts { return host }
        return nil
    }

    /// Whether the device at this address is a webOS TV, and which one.
    func check(_ host: String, onStart: @escaping @Sendable () -> Void = {}) async throws -> FoundTV? {
        guard try await probe(host, onStart), let (client, tv) = try? await connector.greet(host) else { return nil }
        await client.close()
        return tv
    }

    /// Most addresses belong to nothing or to something that isn't a TV. This rules them out quickly.
    private static func isListening(
        _ host: String, onStart: @escaping @Sendable () -> Void
    ) async throws -> Bool {
        try await withThrowingTaskGroup(of: Bool.self) { group in
            for port in [3001, 3000] as [NWEndpoint.Port] {
                group.addTask {
                    let connection = NWConnection(host: NWEndpoint.Host(host), port: port, using: .tcp)
                    defer { connection.cancel() }
                    do {
                        try await connection.open(within: .seconds(1), onStart: onStart)
                        return true
                    } catch ConnectionError.localNetworkDenied {
                        throw ConnectionError.localNetworkDenied
                    } catch {
                        return false
                    }
                }
            }
            defer { group.cancelAll() }
            for try await isOpen in group where isOpen { return true }
            return false
        }
    }
}
