import Foundation

/// A live connection to a TV that has accepted this phone.
@MainActor
final class TVConnection {
    let client: SSAPClient
    let tv: FoundTV
    let clientKey: String
    let macAddresses: [String]
    /// The power state at the time of connecting. Older TVs don't report one.
    let power: JSON?
    let pointer: PointerChannel
    let keyboard: TextSync

    init(
        client: SSAPClient, tv: FoundTV, clientKey: String, macAddresses: [String], power: JSON?,
        open: @escaping TVConnector.SocketOpener
    ) {
        self.client = client
        self.tv = tv
        self.clientKey = clientKey
        self.macAddresses = macAddresses
        self.power = power
        pointer = PointerChannel {
            let path = try await client.request(SSAPURI.pointerSocket)["socketPath"]?.string
            guard let url = path.flatMap(URL.init(string:)) else { throw SSAPError.refused("No pointer socket") }
            return try await open(url)
        }
        keyboard = TextSync(client: client)
    }
}

/// Sends pointer movement, clicks and key presses to the TV, in order.
@MainActor
final class PointerChannel {
    /// Called when events were lost because the TV can't be reached.
    var onFailure: () -> Void = {}

    private let open: @Sendable () async throws -> any MessageSocket
    private var socket: (any MessageSocket)?
    private var queue = PointerQueue()
    private var isSending = false

    init(open: @escaping @Sendable () async throws -> any MessageSocket) {
        self.open = open
    }

    func push(_ event: PointerEvent) {
        queue.push(event)
        start()
    }

    /// Opens the socket ahead of time so the first key press isn't slower than the rest.
    func warmUp() async {
        _ = try? await openSocket()
    }

    func close() {
        socket?.close()
        socket = nil
        queue = PointerQueue()
    }

    private func start() {
        guard !isSending else { return }
        isSending = true
        Task {
            await sendEvents()
            isSending = false
            // Something may have been queued between the last check and now.
            if !queue.isEmpty { start() }
        }
    }

    private func sendEvents() async {
        while let frame = queue.popFrame() {
            do {
                try await openSocket().send(frame)
            } catch {
                socket = nil
                // The TV drops this socket now and then. A fresh one usually works.
                do { try await openSocket().send(frame) } catch {
                    queue = PointerQueue()
                    onFailure()
                    return
                }
            }
            // At most 100 moves a second. Movement that arrives meanwhile is merged.
            if frame.hasPrefix("type:move") { try? await Task.sleep(for: .milliseconds(10)) }
        }
    }

    private func openSocket() async throws -> any MessageSocket {
        if let socket { return socket }
        let opened = try await open()
        // Two callers may have opened one at the same time. Keep the first.
        if let socket {
            opened.close()
            return socket
        }
        socket = opened
        Task { [weak self] in
            // Nothing arrives here. The stream ending means the TV closed the socket.
            for await _ in opened.messages {}
            self?.forget(opened)
        }
        return opened
    }

    private func forget(_ closed: any MessageSocket) {
        if let socket, socket as AnyObject === closed as AnyObject { self.socket = nil }
    }
}

/// Mirrors a text field on the phone into the text field that has focus on the TV.
@MainActor
final class TextSync {
    /// Called when the TV refused the text, usually because no text field is open.
    var onFailure: () -> Void = {}

    private enum Step { case text(String), delete, enter }

    private let client: SSAPClient
    private var steps: [Step] = []
    /// What the TV's text field contains, as far as we typed it.
    private var typed = ""
    private var isSending = false

    init(client: SSAPClient) {
        self.client = client
    }

    /// Makes the TV's text match. Only the difference is sent.
    func update(to text: String) {
        if case .text = steps.last { steps.removeLast() }
        steps.append(.text(text))
        start()
    }

    /// Deletes a character that was on the TV before we started typing.
    func deleteBackward() {
        steps.append(.delete)
        start()
    }

    /// Presses Enter. Typing starts over afterwards.
    func submit() {
        steps.append(.enter)
        start()
    }

    /// Forgets what was typed, for when the TV moves on to another text field.
    func startOver() {
        typed = ""
        steps = []
    }

    private func start() {
        guard !isSending else { return }
        isSending = true
        Task {
            // One request at a time: the TV handles parallel ones in any order.
            while !steps.isEmpty {
                do {
                    try await perform(steps.removeFirst())
                } catch {
                    startOver()
                    onFailure()
                }
            }
            isSending = false
        }
    }

    private func perform(_ step: Step) async throws {
        switch step {
        case .text(let text):
            let edit = TextEdit(from: typed, to: text)
            if edit.deletions > 0 {
                try await client.request(SSAPURI.deleteCharacters, ["count": .number(Double(edit.deletions))])
            }
            if !edit.insertion.isEmpty {
                try await client.request(SSAPURI.insertText, ["text": .string(edit.insertion), "replace": 0])
            }
            typed = text
        case .delete:
            try await client.request(SSAPURI.deleteCharacters, ["count": 1])
        case .enter:
            try await client.request(SSAPURI.enterKey)
            typed = ""
        }
    }
}
