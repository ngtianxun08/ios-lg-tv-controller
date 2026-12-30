import Foundation
import os
import Testing
import UIKit
@testable import AirRemote

/// Uses real connections, with `MockTVServer` in the place of the TV.
@Suite(.serialized, .timeLimit(.minutes(1))) @MainActor
struct NetworkTests {
    let tv = MockTV()

    private func makeRemote() -> Remote {
        Remote(
            connector: .network, sendWakeUp: { WakeOnLAN.send(to: $0) },
            findHost: { await AddressScan(connector: .network).host(of: $0) },
            store: TVStore(defaults: UserDefaults(suiteName: "NetworkTests-\(UUID().uuidString)")!))
    }

    @Test(arguments: [true, false])
    func controlsATV(encrypted: Bool) async throws {
        let server = MockTVServer(tv: tv)
        try server.start(encrypted: encrypted)
        defer { server.stop() }
        let remote = makeRemote()
        defer { remote.suspend() }

        remote.select(host: "127.0.0.1")
        try await expect { remote.status == .connected }
        #expect(remote.tv?.name == "LG OLED65C3PUA")
        try await expect { remote.state.apps.count == 12 && remote.state.inputs.count == 3 }

        for _ in 0..<50 { remote.movePointer(dx: 3, dy: 1) }
        remote.click()
        remote.press(.volumeUp)
        try await expect { remote.state.volume == 13 }
        #expect(tv.pointerFrames.suffix(2) == ["type:click\n\n", "type:button\nname:VOLUMEUP\n\n"])

        try await #require(remote.connection).client.closeIfUnresponsive()
        #expect(remote.status == .connected)
    }

    @Test func sendsNothingUnusualInItsRequests() async throws {
        let server = MockTVServer(tv: tv)
        try server.start()
        defer { server.stop() }
        let (client, _) = try await TVConnector.network.greet("127.0.0.1")
        await client.close()
        // Some firmware refuses connections with an Origin or with extensions it doesn't know.
        let headers = try #require(tv.headers.first)
        #expect(Set(headers.keys) == ["host", "upgrade", "connection", "sec-websocket-key", "sec-websocket-version"])
        #expect(headers["host"] == "127.0.0.1:3001")
    }

    @Test func receivesLongMessages() async throws {
        tv.addApps(2000)
        let server = MockTVServer(tv: tv)
        try server.start()
        defer { server.stop() }
        let remote = makeRemote()
        defer { remote.suspend() }
        remote.select(host: "127.0.0.1")
        try await expect { remote.state.apps.count == 2012 }
    }

    @Test func noticesWhenTheTVHangsUp() async throws {
        let server = MockTVServer(tv: tv)
        try server.start()
        defer { server.stop() }
        let remote = makeRemote()
        defer { remote.suspend() }
        remote.select(host: "127.0.0.1")
        try await expect { remote.status == .connected }
        tv.isReachable = false
        try await expect { remote.status == .connecting }
        tv.isReachable = true
        try await expect { remote.status == .connected }
    }

    @Test func reportsAnAddressWithoutATV() async throws {
        let start = ContinuousClock.now
        await #expect(throws: ConnectionError.unreachable) { try await TVConnector.network.greet("127.0.0.1") }
        // Refused connections shouldn't wait for a timeout.
        #expect(ContinuousClock.now - start < .seconds(1.5))
    }

    @Test func findsTVsOnTheNetwork() async throws {
        let server = MockTVServer(tv: tv)
        try server.start()
        defer { server.stop() }
        #expect(!LocalNetwork.current.isEmpty)
        let finder = TVFinder(connector: .network)
        let search = Task { await finder.search() }
        defer { search.cancel() }
        try await expect(within: .seconds(15)) { !finder.tvs.isEmpty }
        let found = try #require(finder.tvs.first)
        #expect(found.uuid == tv.uuid)
        #expect(found.name == "LG OLED65C3PUA")
        #expect(found.host == LocalNetwork.current.first?.address.description)

        // Also how a TV is found again after its address changed.
        let saved = SavedTV(uuid: tv.uuid, name: "TV", host: "10.9.8.7")
        #expect(await AddressScan(connector: .network).host(of: saved) == found.host)
    }

    @Test func triesNoMoreAddressesOnceCancelled() async throws {
        let tried = OSAllocatedUnfairLock(initialState: 0)
        let scan = AddressScan(connector: .network) { _, onStart in
            tried.withLock { $0 += 1 }
            onStart()
            try? await Task.sleep(for: .seconds(60))
            return false
        }
        let search = Task { try await scan.run { _ in } }
        try await expect { tried.withLock { $0 } == 48 }
        search.cancel()
        _ = await search.result
        #expect(tried.withLock { $0 } == 48)
    }

    /// Otherwise a slow phone gets hundreds of connections to work through before it hears the TV.
    @Test func waitsUntilTheSystemHasGotToTheLastAddress() async throws {
        let tried = OSAllocatedUnfairLock(initialState: 0)
        let scan = AddressScan(connector: .network) { _, onStart in
            let count = tried.withLock { count in
                count += 1
                return count
            }
            if count < 5 { onStart() }
            try? await Task.sleep(for: .seconds(60))
            return false
        }
        let search = Task { try await scan.run { _ in } }
        defer { search.cancel() }
        try await expect { tried.withLock { $0 } == 5 }
        try await Task.sleep(for: .milliseconds(200))
        #expect(tried.withLock { $0 } == 5)
    }

    @Test func wakesATV() async throws {
        let server = MockTVServer(tv: tv)
        try server.listenForWakeUps(on: 40_009)
        defer { server.stop() }
        WakeOnLAN.send(to: SavedTV(name: "TV", host: "127.0.0.1", macAddresses: ["A0:B1:C2:D3:E4:F5"]), port: 40_009)
        try await expect { tv.wakeUps > 0 }
    }

    @Test func everySymbolExists() {
        let symbols = RemoteKey.allCases.compactMap(\.symbol) + Shortcut.builtIn.compactMap(\.symbol)
            + Mode.allCases.map(\.symbol)
        for symbol in symbols { #expect(UIImage(systemName: symbol) != nil, "\(symbol)") }
    }
}
