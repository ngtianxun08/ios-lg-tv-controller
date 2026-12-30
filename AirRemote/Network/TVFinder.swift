import Foundation
import Network
import Observation

/// Looks for LG TVs on the same Wi-Fi network.
@MainActor @Observable
final class TVFinder {
    enum Problem { case noWiFi, permissionDenied }

    private(set) var tvs: [FoundTV] = []
    private(set) var problem: Problem?

    private let scan: AddressScan

    init(connector: TVConnector) {
        scan = AddressScan(connector: connector)
    }

    /// Searches until the calling task is cancelled.
    func search() async {
        async let announced: Void = followAnnouncements()
        async let scanned: Void = scanRepeatedly()
        _ = await (announced, scanned)
    }

    /// TVs from before 2019 don't announce themselves, so every address is tried as well.
    private func scanRepeatedly() async {
        while !Task.isCancelled {
            if LocalNetwork.current.isEmpty {
                problem = .noWiFi
            } else {
                do {
                    try await scan.run { await self.add($0) }
                    problem = nil
                } catch ConnectionError.localNetworkDenied {
                    // Also the case while iOS is still asking for permission.
                    problem = .permissionDenied
                } catch {}
            }
            try? await Task.sleep(for: .seconds(2))
        }
    }

    /// TVs with AirPlay announce themselves, which finds them right away. It also
    /// tells the name the user gave the TV.
    private func followAnnouncements() async {
        let browser = NWBrowser(for: .bonjour(type: "_airplay._tcp", domain: nil), using: .tcp)
        let (updates, update) = AsyncStream.makeStream(of: Set<NWBrowser.Result>.self)
        browser.browseResultsChangedHandler = { results, _ in update.yield(results) }
        browser.start(queue: .localNetwork)
        defer { browser.cancel() }

        await withTaskGroup(of: Void.self) { group in
            var seen: Set<NWEndpoint> = []
            for await results in updates {
                for endpoint in results.map(\.endpoint) where seen.insert(endpoint).inserted {
                    guard case .service(let name, _, _, _) = endpoint else { continue }
                    group.addTask { [scan] in
                        guard let host = await Self.address(of: endpoint), var tv = try? await scan.check(host)
                        else { return }
                        // The default name is the model with some decoration. Only a name of its own is better.
                        let model = tv.name.replacingOccurrences(of: "LG ", with: "")
                        if !name.contains(model) { tv.name = name }
                        await self.add(tv)
                    }
                }
            }
        }
    }

    private nonisolated static func address(of service: NWEndpoint) async -> String? {
        let parameters = NWParameters.tcp
        (parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options)?.version = .v4
        let connection = NWConnection(to: service, using: parameters)
        defer { connection.cancel() }
        guard (try? await connection.open(within: .seconds(3))) != nil,
              case .hostPort(.ipv4(let address), _) = connection.currentPath?.remoteEndpoint
        else { return nil }
        // The text may end in the interface, as in 192.168.1.20%en0.
        return "\(address)".split(separator: "%").first.map(String.init)
    }

    private func add(_ tv: FoundTV) {
        if let index = tvs.firstIndex(where: { $0.id == tv.id }) {
            // Don't replace a name the user chose with a model number.
            if tvs[index].host != tv.host { tvs[index].host = tv.host }
            if !tv.name.hasPrefix("LG ") { tvs[index].name = tv.name }
        } else {
            tvs.append(tv)
        }
        problem = nil
    }
}
