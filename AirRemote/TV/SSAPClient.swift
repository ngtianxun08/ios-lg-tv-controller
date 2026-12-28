import os

/// Requests and subscriptions over one WebSocket to the TV.
///
/// A client lives as long as its connection. Reconnecting means making a new one.
actor SSAPClient {
    /// LG TVs don't repeat the ID of a hello in their answer, so it is recognized by its kind.
    private static let helloID = "hello"
    private static let log = Logger(subsystem: "AirRemote", category: "TV")

    private let socket: any MessageSocket
    private var inboxes: [String: AsyncStream<SSAPMessage>.Continuation] = [:]
    private var messageCount = 0
    private var isClosed = false
    private let closed: AsyncStream<Never>
    private let closedSignal: AsyncStream<Never>.Continuation

    init(socket: any MessageSocket) {
        self.socket = socket
        (closed, closedSignal) = AsyncStream.makeStream(of: Never.self)
        Task { await deliverMessages() }
    }

    private func deliverMessages() async {
        for await text in socket.messages {
            guard let message = SSAPMessage(text: text) else { continue }
            inboxes[message.kind == .hello ? Self.helloID : message.id]?.yield(message)
        }
        close()
    }

    func close() {
        guard !isClosed else { return }
        isClosed = true
        socket.close()
        inboxes.values.forEach { $0.finish() }
        inboxes = [:]
        closedSignal.finish()
    }

    /// Returns when the connection closes or the calling task is cancelled.
    nonisolated func waitUntilClosed() async {
        for await _ in closed {}
    }

    /// Notices a TV that vanished without closing the connection, for example
    /// because it lost power or left the Wi-Fi.
    func closeWhenUnresponsive(checkingEvery interval: Duration = .seconds(10)) async {
        while !isClosed, (try? await Task.sleep(for: interval)) != nil {
            await closeIfUnresponsive()
        }
    }

    func closeIfUnresponsive() async {
        do {
            // A busy TV can take a few seconds to answer.
            try await withTimeout(.seconds(6)) { [socket] in try await socket.ping() }
        } catch {
            if !Task.isCancelled { close() }
        }
    }

    /// Sends a message and returns everything the TV sends back for it.
    func exchange(
        _ kind: SSAPMessage.Kind, _ uri: String? = nil, _ payload: JSON = [:]
    ) async throws -> AsyncStream<SSAPMessage> {
        try await post(kind, uri, payload).replies
    }

    /// Sends a message and returns the TV's first answer to it.
    func firstReply(
        to kind: SSAPMessage.Kind, _ uri: String? = nil, _ payload: JSON = [:], timeout: Duration = .seconds(10)
    ) async throws -> SSAPMessage {
        let (id, replies) = try await post(kind, uri, payload)
        defer { inboxes[id] = nil }
        return try await withTimeout(timeout) {
            for await reply in replies { return reply }
            throw SSAPError.closed
        }
    }

    @discardableResult
    func request(_ uri: String, _ payload: JSON = [:], timeout: Duration = .seconds(10)) async throws -> JSON {
        let reply = try await firstReply(to: .request, uri, payload, timeout: timeout)
        return try result(of: reply, from: uri)
    }

    /// Calls `handle` with the current value and every later change until the
    /// connection closes, or only with the current value if the TV doesn't offer changes.
    func follow(_ uri: String, handle: @Sendable (JSON) async -> Void) async {
        guard let replies = try? await exchange(.subscribe, uri) else { return }
        var isFirst = true
        for await reply in replies {
            // Individual updates may be errors, for example while an app is closing.
            if let payload = try? result(of: reply, from: uri) {
                await handle(payload)
            } else if isFirst, let payload = try? await request(uri) {
                await handle(payload)
            }
            isFirst = false
        }
    }

    /// Notes what the TV refused. Which services and permissions exist differs from TV to TV.
    private func result(of reply: SSAPMessage, from uri: String) throws -> JSON {
        do {
            return try reply.result()
        } catch {
            Self.log.error("\(uri, privacy: .public): \(String(describing: error), privacy: .public)")
            throw error
        }
    }

    private func post(
        _ kind: SSAPMessage.Kind, _ uri: String?, _ payload: JSON
    ) async throws -> (id: String, replies: AsyncStream<SSAPMessage>) {
        guard !isClosed else { throw SSAPError.closed }
        messageCount += 1
        let id = kind == .hello ? Self.helloID : "\(kind.rawValue)_\(messageCount)"
        let (replies, inbox) = AsyncStream.makeStream(of: SSAPMessage.self)
        inboxes[id] = inbox
        do {
            try await socket.send(SSAPMessage(kind, id: id, uri: uri, payload: payload).text)
        } catch {
            inboxes[id] = nil
            throw SSAPError.closed
        }
        return (id, replies)
    }
}
