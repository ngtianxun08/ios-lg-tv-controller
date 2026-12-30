import Foundation
import Network

/// A WebSocket to the TV.
final class NetworkSocket: MessageSocket {
    let messages: AsyncStream<String>

    private let incoming: AsyncStream<String>.Continuation
    private let connection: NWConnection

    private init(url: URL) {
        let tcp = NWProtocolTCP.Options()
        // Pointer movement is many tiny messages. Holding them back to combine them makes it stutter.
        tcp.noDelay = true

        let webSocket = NWProtocolWebSocket.Options()
        webSocket.autoReplyPing = true
        // The list of installed apps can be long.
        webSocket.maximumMessageSize = 16 << 20
        // The system leaves out the port. Everything else that connects to LG TVs sends it.
        if let host = url.host(), let port = url.port {
            webSocket.setAdditionalHeaders([("Host", "\(host):\(port)")])
        }

        let parameters = NWParameters(tls: url.scheme == "wss" ? Self.tls : nil, tcp: tcp)
        parameters.defaultProtocolStack.applicationProtocols.insert(webSocket, at: 0)
        parameters.prohibitedInterfaceTypes = [.cellular]
        parameters.serviceClass = .responsiveData
        connection = NWConnection(to: .url(url), using: parameters)
        (messages, incoming) = AsyncStream.makeStream(of: String.self)
    }

    deinit { connection.cancel() }

    /// LG TVs sign their own certificate, and all of them use the same one. There
    /// is nothing to check it against, so encryption here only keeps out onlookers.
    private static var tls: NWProtocolTLS.Options {
        let options = NWProtocolTLS.Options()
        sec_protocol_options_set_verify_block(
            options.securityProtocolOptions, { _, _, accept in accept(true) }, .localNetwork)
        return options
    }

    static func open(_ url: URL) async throws -> any MessageSocket {
        let socket = NetworkSocket(url: url)
        try await socket.connection.open(within: .seconds(3))
        socket.watch()
        socket.receive()
        return socket
    }

    private func watch() {
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled: self?.close()
            default: break
            }
        }
        // Leaving the Wi-Fi doesn't end the connection by itself.
        connection.viabilityUpdateHandler = { [weak self] isViable in
            if !isViable { self?.close() }
        }
    }

    private func receive() {
        connection.receiveMessage { [weak self] data, context, _, error in
            guard let self else { return }
            let metadata = context?.protocolMetadata(definition: NWProtocolWebSocket.definition)
                as? NWProtocolWebSocket.Metadata
            // When the TV hangs up, this arrives without any message in it.
            guard error == nil, let metadata, metadata.opcode != .close else { return close() }
            if metadata.opcode == .text, let data { incoming.yield(String(decoding: data, as: UTF8.self)) }
            receive()
        }
    }

    func send(_ text: String) async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, any Error>) in
            send(Data(text.utf8), NWProtocolWebSocket.Metadata(opcode: .text)) { error in
                if let error { done.resume(throwing: error) } else { done.resume() }
            }
        }
    }

    func ping() async throws {
        let (pongs, answer) = AsyncStream.makeStream(of: Void.self)
        let ping = NWProtocolWebSocket.Metadata(opcode: .ping)
        ping.setPongHandler(.localNetwork) { error in
            if error == nil { answer.yield() }
            answer.finish()
        }
        send(Data("ping".utf8), ping) { error in
            if error != nil { answer.finish() }
        }
        for await _ in pongs { return }
        throw SSAPError.closed
    }

    private func send(
        _ data: Data, _ metadata: NWProtocolWebSocket.Metadata, completion: @escaping @Sendable (NWError?) -> Void
    ) {
        let context = NWConnection.ContentContext(identifier: "message", metadata: [metadata])
        connection.send(content: data, contentContext: context, completion: .contentProcessed(completion))
    }

    func close() {
        connection.cancel()
        incoming.finish()
    }
}

extension DispatchQueue {
    /// Where the system delivers everything that happens on connections.
    static let localNetwork = DispatchQueue(label: "Local network", qos: .userInteractive)
}

extension NWConnection {
    /// Starts the connection and returns once it is established. Cancels it if that fails.
    /// - Parameter onStart: Called once the system has got to this connection.
    func open(within limit: Duration, onStart: @escaping @Sendable () -> Void = {}) async throws {
        let (states, updates) = AsyncStream.makeStream(of: State.self)
        stateUpdateHandler = { state in
            if state == .preparing { onStart() }
            updates.yield(state)
        }
        start(queue: .localNetwork)
        do {
            try await withTimeout(limit) {
                for await state in states {
                    switch state {
                    case .ready: return
                    // "Waiting" includes a refused connection. The system would try again
                    // whenever the network changes, but we would rather know now.
                    case .waiting, .failed, .cancelled: throw ConnectionError.unreachable
                    default: break
                    }
                }
                throw CancellationError()
            }
        } catch {
            let isDenied = currentPath?.unsatisfiedReason == .localNetworkDenied
            cancel()
            throw isDenied ? ConnectionError.localNetworkDenied : error
        }
    }
}
