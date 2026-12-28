import CryptoKit
import Foundation
import Network
import UIKit

/// Puts a `MockTV` on the network, with the same ports and protocols as a real one.
///
/// WebSocket is done by hand on purpose. It shows what the app really sends,
/// which a framework that is just as lenient as the app would hide.
final class MockTVServer: @unchecked Sendable {
    let tv: MockTV
    private let queue = DispatchQueue(label: "MockTVServer")
    private var listeners: [NWListener] = []

    init(tv: MockTV) { self.tv = tv }

    /// Newer TVs listen on 3001 with encryption, older ones on 3000 without.
    func start(encrypted: Bool = true) throws {
        let parameters: NWParameters = encrypted ? NWParameters(tls: try Self.tls()) : .tcp
        let port: NWEndpoint.Port = encrypted ? 3001 : 3000
        tv.baseURL = encrypted ? "wss://127.0.0.1:3001" : "ws://127.0.0.1:3000"
        try listen(using: parameters, on: port) { [self] connection in
            Peer(connection, tv: tv).start(on: queue)
        }
    }

    /// Wakes the TV up when a Wake-on-LAN packet arrives.
    func listenForWakeUps(on port: NWEndpoint.Port = 9) throws {
        try listen(using: .udp, on: port) { [self] connection in
            connection.start(queue: queue)
            connection.receiveMessage { [tv] packet, _, _, _ in
                if let packet, packet.count == 102, packet.prefix(6).allSatisfy({ $0 == 0xFF }) { tv.wakeUp() }
                connection.cancel()
            }
        }
    }

    func stop() {
        tv.dropConnections()
        listeners.forEach { $0.cancel() }
        listeners = []
    }

    /// Returns once the port is open.
    private func listen(
        using parameters: NWParameters, on port: NWEndpoint.Port, accept: @escaping @Sendable (NWConnection) -> Void
    ) throws {
        parameters.allowLocalEndpointReuse = true
        let deadline = Date(timeIntervalSinceNow: 5)
        while true {
            let listener = try NWListener(using: parameters, on: port)
            let start = Start()
            listener.newConnectionHandler = accept
            listener.stateUpdateHandler = { start.update($0) }
            listener.start(queue: queue)
            do {
                try start.wait()
                return listeners.append(listener)
            } catch NWError.posix(.EADDRINUSE) where deadline.timeIntervalSinceNow > 0 {
                // The port of a server that was just stopped stays taken for a moment.
                listener.cancel()
                Thread.sleep(forTimeInterval: 0.05)
            }
        }
    }

    /// Lets a test wait for a listener without async code, which XCTest can't interrupt when something fails.
    private final class Start: @unchecked Sendable {
        private let isDecided = DispatchSemaphore(value: 0)
        private var error: NWError?

        func update(_ state: NWListener.State) {
            switch state {
            case .ready: isDecided.signal()
            case .failed(let error), .waiting(let error):
                self.error = error
                isDecided.signal()
            default: break
            }
        }

        func wait() throws {
            guard isDecided.wait(timeout: .now() + 10) == .success else { throw NWError.posix(.ETIMEDOUT) }
            if let error { throw error }
        }
    }

    private static func tls() throws -> NWProtocolTLS.Options {
        var items: CFArray?
        let certificate = Data(base64Encoded: certificate, options: .ignoreUnknownCharacters)! as CFData
        let status = SecPKCS12Import(certificate, [kSecImportExportPassphrase: "mock"] as CFDictionary, &items)
        guard status == errSecSuccess, let item = (items as? [[String: Any]])?.first,
              let identity = item[kSecImportItemIdentity as String]
        else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
        let options = NWProtocolTLS.Options()
        sec_protocol_options_set_local_identity(
            options.securityProtocolOptions, sec_identity_create(identity as! SecIdentity)!)
        return options
    }

    /// One connection from the app.
    private final class Peer: @unchecked Sendable {
        private let connection: NWConnection
        private let tv: MockTV
        private var received = Data()
        private var session: MockTV.Session?

        init(_ connection: NWConnection, tv: MockTV) {
            self.connection = connection
            self.tv = tv
        }

        func start(on queue: DispatchQueue) {
            connection.start(queue: queue)
            receive()
        }

        private func receive() {
            connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 16) { [self] data, _, isComplete, error in
                received.append(data ?? Data())
                while session == nil ? readRequest() : readFrame() {}
                if isComplete || error != nil {
                    session?.closed()
                    connection.cancel()
                } else {
                    receive()
                }
            }
        }

        private func readRequest() -> Bool {
            guard let end = received.range(of: Data("\r\n\r\n".utf8)) else { return false }
            let lines = String(decoding: received[..<end.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
            received = Data(received[end.upperBound...])
            let path = String(lines[0].split(separator: " ")[1])
            let headers = Dictionary(lines.dropFirst().map { line -> (String, String) in
                let parts = line.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
                return (parts[0].lowercased(), parts.count > 1 ? parts[1] : "")
            }, uniquingKeysWith: { "\($0), \($1)" })
            tv.note(headers: headers)

            guard let key = headers["sec-websocket-key"] else {
                sendIcon(for: path)
                return true
            }
            session = tv.connect(
                path: path,
                send: { [weak self] in self?.send(frame: 0x1, Data($0.utf8)) },
                close: { [weak self] in self?.connection.cancel() })
            guard session != nil else {
                connection.cancel()
                return false
            }
            let digest = Insecure.SHA1.hash(data: Data((key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").utf8))
            send(Data("""
                HTTP/1.1 101 Switching Protocols\r
                Upgrade: websocket\r
                Connection: Upgrade\r
                Sec-WebSocket-Accept: \(Data(digest).base64EncodedString())\r
                \r

                """.utf8))
            return true
        }

        private func readFrame() -> Bool {
            let bytes = [UInt8](received)
            guard bytes.count >= 6 else { return false }
            var length = Int(bytes[1] & 0x7F), offset = 2
            if length == 126 {
                length = Int(bytes[2]) << 8 | Int(bytes[3])
                offset = 4
            } else if length == 127 {
                guard bytes.count >= 14 else { return false }
                length = bytes[2..<10].reduce(0) { $0 << 8 | Int($1) }
                offset = 10
            }
            // Clients have to mask what they send.
            guard bytes[1] & 0x80 != 0, bytes.count >= offset + 4 + length else { return false }
            let mask = bytes[offset..<offset + 4].map { $0 }
            let payload = bytes[(offset + 4)..<(offset + 4 + length)].enumerated().map { $1 ^ mask[$0 % 4] }
            received = Data(bytes[(offset + 4 + length)...])

            switch bytes[0] & 0x0F {
            case 0x1: session?.receive(String(decoding: payload, as: UTF8.self))
            case 0x8:
                send(frame: 0x8, Data(payload))
                connection.cancel()
            case 0x9: send(frame: 0xA, Data(payload))
            default: break
            }
            return true
        }

        private func send(frame kind: UInt8, _ payload: Data) {
            var frame = Data([0x80 | kind])
            switch payload.count {
            case ..<126: frame.append(UInt8(payload.count))
            case ..<65536: frame.append(contentsOf: [126, UInt8(payload.count >> 8), UInt8(payload.count & 0xFF)])
            default:
                frame.append(127)
                frame.append(contentsOf: (0..<8).reversed().map { UInt8(payload.count >> ($0 * 8) & 0xFF) })
            }
            send(frame + payload)
        }

        private func send(_ data: Data) {
            connection.send(content: data, completion: .contentProcessed { _ in })
        }

        /// A colored square with the app's initial.
        private func sendIcon(for path: String) {
            let id = path.replacingOccurrences(of: "/icons/", with: "").replacingOccurrences(of: ".png", with: "")
            let title = MockTV.installedApps.first { $0.0 == id }?.1 ?? "?"
            let hue = CGFloat(id.utf8.reduce(7) { ($0 &* 31 &+ Int($1)) % 360 }) / 360
            let size = CGSize(width: 116, height: 116)
            let image = UIGraphicsImageRenderer(size: size, format: .preferred()).pngData { context in
                UIColor(hue: hue, saturation: 0.65, brightness: 0.75, alpha: 1).setFill()
                context.fill(CGRect(origin: .zero, size: size))
                let text = NSAttributedString(string: String(title.prefix(1)), attributes: [
                    .font: UIFont.systemFont(ofSize: 64, weight: .bold), .foregroundColor: UIColor.white,
                ])
                text.draw(at: CGPoint(x: (size.width - text.size().width) / 2, y: (size.height - text.size().height) / 2))
            }
            send(Data("""
                HTTP/1.1 200 OK\r
                Content-Type: image/png\r
                Content-Length: \(image.count)\r
                \r

                """.utf8) + image)
        }
    }

    /// Made for these tests. It protects nothing.
    private static let certificate = """
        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
        eESaf9MJSjD4XQWsgBccBAhn9ljhlRtQBQICCAA=
        """
}
