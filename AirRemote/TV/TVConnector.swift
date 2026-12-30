import Foundation

enum ConnectionError: Error, Hashable {
    /// Nothing answered: the TV is off, on another network, or has a new address.
    case unreachable
    /// iOS blocks the app from the local network until the user allows it.
    case localNetworkDenied
    /// The TV knows this phone but isn't ready yet. Happens while it starts up.
    case notReady
    /// The viewer said no on the TV, or didn't answer in time.
    case declined
    case wrongPIN
    /// The TV refused to pair without asking anyone.
    case refused(String)

    /// Whether trying again by itself makes sense. Anything that would put a
    /// question on the TV screen has to be started by the user.
    var isTransient: Bool {
        switch self {
        case .unreachable, .localNetworkDenied, .notReady: true
        case .declined, .wrongPIN, .refused: false
        }
    }
}

/// Opens connections to a TV and registers this phone with it.
struct TVConnector: Sendable {
    typealias SocketOpener = @Sendable (URL) async throws -> any MessageSocket

    /// Tells the user what to do on the TV. For a PIN, returns what they typed.
    typealias Approval = @Sendable (PairingMethod) async -> String?

    let open: SocketOpener

    /// Connects and asks the TV who it is. Needs no permission and shows nothing on the TV.
    func greet(_ host: String) async throws -> (client: SSAPClient, tv: FoundTV) {
        // Current firmware only accepts the encrypted port, TVs from before 2018 only have the other one.
        for address in ["wss://\(host):3001", "ws://\(host):3000"] {
            guard let url = URL(string: address) else { continue }
            do {
                let client = SSAPClient(socket: try await open(url))
                do {
                    let hello = try await client.firstReply(to: .hello, timeout: .seconds(5)).result()
                    // Newer firmware answers this only before registration.
                    let info = try? await client.request(SSAPURI.systemInfo, timeout: .seconds(3))
                    return (client, FoundTV(host: host, hello: hello, systemInfo: info))
                } catch {
                    await client.close()
                    throw error
                }
            } catch ConnectionError.localNetworkDenied {
                throw ConnectionError.localNetworkDenied
            } catch {
                try Task.checkCancellation()
            }
        }
        throw ConnectionError.unreachable
    }

    /// Connects and registers. The TV asks its viewer for approval if it doesn't know this phone.
    func connect(to saved: SavedTV, method: PairingMethod, approval: Approval) async throws -> TVConnection {
        let (client, tv) = try await greet(saved.host)
        do {
            // Routers reassign addresses. The question must not pop up on somebody else's TV.
            if let expected = saved.uuid, let actual = tv.uuid, actual != expected {
                throw ConnectionError.unreachable
            }
            let key = try await register(client, clientKey: saved.clientKey, method: method, approval: approval)
            let network = try? await client.request(SSAPURI.connectionInfo, timeout: .seconds(3))
            let power = try? await client.request(SSAPURI.powerState, timeout: .seconds(3))
            return await TVConnection(
                client: client, tv: tv, clientKey: key, macAddresses: network?.macAddresses ?? [],
                power: power, open: open)
        } catch {
            await client.close()
            throw error
        }
    }

    private func register(
        _ client: SSAPClient, clientKey: String?, method: PairingMethod, approval: Approval
    ) async throws -> String {
        func ask(signed: Bool) async throws -> (AsyncStream<SSAPMessage>, SSAPMessage) {
            let payload = Registration.payload(clientKey: clientKey, method: method, signed: signed)
            let replies = try await client.exchange(.register, nil, payload)
            guard let first = try await next(in: replies, within: .seconds(10)) else { throw ConnectionError.unreachable }
            return (replies, first)
        }

        var (replies, reply) = try await ask(signed: true)
        if reply.kind == .error {
            (replies, reply) = try await ask(signed: false)
        }
        if reply.kind == .error {
            throw clientKey == nil ? ConnectionError.refused(reply.error ?? "") : .notReady
        }

        if reply.kind == .response {
            // The question is on the TV screen now.
            let pin = await approval(method)
            try Task.checkCancellation()
            let answer = if method == .pin {
                try await confirm(pin: pin ?? "", client, replies)
            } else {
                // The TV itself gives up after two minutes.
                try await next(in: replies, within: .seconds(130))
            }
            guard let answer, answer.kind == .registered else { throw ConnectionError.declined }
            reply = answer
        }

        guard let key = reply.payload?["client-key"]?.string ?? clientKey else { throw ConnectionError.declined }
        return key
    }

    /// The TV confirms a correct PIN by completing the registration. It only
    /// needs to answer the PIN request itself when the PIN is wrong.
    private func confirm(
        pin: String, _ client: SSAPClient, _ replies: AsyncStream<SSAPMessage>
    ) async throws -> SSAPMessage? {
        let pinReplies = try await client.exchange(.request, SSAPURI.setPIN, ["pin": .string(pin)])
        return try await withTimeout(.seconds(15)) {
            try await withThrowingTaskGroup(of: SSAPMessage?.self) { group in
                group.addTask {
                    for await reply in replies { return reply }
                    return nil
                }
                group.addTask {
                    for await reply in pinReplies {
                        do { _ = try reply.result() } catch { throw ConnectionError.wrongPIN }
                    }
                    return nil
                }
                defer { group.cancelAll() }
                return try await group.next() ?? nil
            }
        }
    }

    private func next(in replies: AsyncStream<SSAPMessage>, within limit: Duration) async throws -> SSAPMessage? {
        do {
            return try await withTimeout(limit) {
                for await reply in replies { return reply }
                return nil
            }
        } catch SSAPError.timedOut {
            return nil
        }
    }
}
