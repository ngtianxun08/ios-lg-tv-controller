import Foundation
import Network

/// Finds TVs by trying every address on the local network.
struct AddressScan: Sendable {
    let connector: TVConnector

    /// Few enough at a time that home routers don't start dropping connections.
    private static let parallelChecks = 48

    /// Tries every address once and calls `found` for each TV.
    /// - Throws: `ConnectionError.localNetworkDenied` if iOS doesn't let the app use the network.
    func run(found: @escaping @Sendable (FoundTV) async -> Void) async throws {
        var hosts = LocalNetwork.current.flatMap(\.candidates).map(\.description)[...]
        try await withThrowingTaskGroup(of: Void.self) { group in
            func checkNext() {
                guard let host = hosts.popFirst() else { return }
                group.addTask {
                    if let tv = try await check(host) { await found(tv) }
                }
            }
            for _ in 0..<Self.parallelChecks { checkNext() }
            while try await group.next() != nil { checkNext() }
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
    func check(_ host: String) async throws -> FoundTV? {
        guard try await isListening(host), let (client, tv) = try? await connector.greet(host) else { return nil }
        await client.close()
        return tv
    }

    /// Most addresses belong to nothing or to something that isn't a TV. This rules them out quickly.
    private func isListening(_ host: String) async throws -> Bool {
        try await withThrowingTaskGroup(of: Bool.self) { group in
            for port in [3001, 3000] as [NWEndpoint.Port] {
                group.addTask {
                    let connection = NWConnection(host: NWEndpoint.Host(host), port: port, using: .tcp)
                    defer { connection.cancel() }
                    do {
                        try await connection.open(within: .seconds(1))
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
