import Foundation

/// A stand-in for an LG TV. It answers the way webOS does and records what it was asked to do.
///
/// It only deals in text messages. Something else has to carry them: `MockTVServer`
/// listens on real ports, the unit tests connect to it directly.
final class MockTV: @unchecked Sendable {
    enum Viewer { case accepts, declines, looksAway }

    /// A message, or the name of a service that was called, with its payload as sorted JSON.
    struct Request: Equatable { var uri: String, payload: String }

    // How this TV behaves. Set before connecting.
    var uuid = "7f1c2a30-0c5e-4d1b-9d0e-3a5b6c7d8e9f"
    var model = "OLED65C3PUA"
    var viewer = Viewer.accepts
    var pin = "31415926"
    var refusesSignedManifest = false
    var hasPowerService = true
    var ignoresTurnOff = false
    /// Whether its headphones are switched on and close enough to connect.
    var headphonesAreInReach = true
    /// Older TVs only tell which headphones there are when asked.
    var announcesHeadphones = true
    /// Where the app can reach this TV, for the pointer socket.
    var baseURL = "wss://127.0.0.1:3001"
    /// The only address this TV answers at. Nil means any.
    var host: String?

    private let lock = NSRecursiveLock()
    private var sessions: [Session] = []
    private var knownKeys: Set<String> = []
    private var _requests: [Request] = []
    private var _pointerFrames: [String] = []
    private var _headers: [[String: String]] = []
    private var _wakeUps = 0
    private var _text = ""
    private var isFocused = false
    private var _isStartingUp = false
    private var _isReachable = true
    private var power = "Active"
    private var volume = 12
    private var isMuted = false
    private var _headphonesAreConnected = false
    private var foregroundApp = "com.webos.app.home"
    private var apps = MockTV.installedApps

    static let installedApps = [
        ("netflix", "Netflix"), ("youtube.leanback.v4", "YouTube"), ("amazon", "Prime Video"),
        ("com.disney.disneyplus-prod", "Disney+"), ("com.apple.appletv", "Apple TV"),
        ("spotify-beehive", "Spotify"), ("com.webos.app.browser", "Web Browser"),
        ("com.palm.app.settings", "Settings"), ("com.webos.app.livetv", "Live TV"),
        ("com.webos.app.photovideo", "Media Player"), ("hulu", "Hulu"), ("plex", "Plex"),
    ]
    static let inputs = [
        ("HDMI_1", "Apple TV", "com.webos.app.hdmi1", true), ("HDMI_2", "PlayStation 5", "com.webos.app.hdmi2", true),
        ("HDMI_3", "HDMI 3", "com.webos.app.hdmi3", false),
    ]

    /// Paired with this TV.
    static let headphones = (address: "38:18:4c:00:00:01", name: "WH-1000XM5")

    // MARK: Looking inside

    var requests: [Request] { lock.withLock { _requests } }
    var pointerFrames: [String] { lock.withLock { _pointerFrames } }
    var registrations: Int { requests.filter { $0.uri == "register" }.count }
    var wakeUps: Int { lock.withLock { _wakeUps } }
    var level: Int { lock.withLock { volume } }
    var headphonesAreConnected: Bool { lock.withLock { _headphonesAreConnected } }
    /// What is in the TV's text field.
    var text: String { lock.withLock { _text } }
    var foregroundAppID: String { lock.withLock { foregroundApp } }
    var isOn: Bool { lock.withLock { power == "Active" } }

    /// The HTTP headers of every request, if this TV is on a real network.
    var headers: [[String: String]] { lock.withLock { _headers } }

    func note(headers: [String: String]) { lock.withLock { _headers.append(headers) } }

    func calls(to service: String) -> [String] {
        requests.filter { $0.uri == "ssap://" + service }.map(\.payload)
    }

    // MARK: Things that happen to a TV

    /// A TV that is starting up knows its phones but refuses them for a while.
    var isStartingUp: Bool {
        get { lock.withLock { _isStartingUp } }
        set { lock.withLock { _isStartingUp = newValue } }
    }

    /// Off the network altogether, for example because the power is out.
    var isReachable: Bool {
        get { lock.withLock { _isReachable } }
        set { lock.withLock { _isReachable = newValue; if !newValue { closeAll() } } }
    }

    func addApps(_ count: Int) {
        lock.withLock { apps += (1...count).map { ("com.example.app\($0)", "Example App Number \($0)") } }
    }

    /// What the viewer did when the phone connected for the first time.
    func approve(_ clientKey: String) { lock.withLock { _ = knownKeys.insert(clientKey) } }

    func forgetPhones() { lock.withLock { knownKeys = [] } }

    func dropConnections() { lock.withLock { closeAll() } }

    func dropPointerSockets() { lock.withLock { sessions.filter(\.isPointer).forEach { $0.end() } } }

    func turnVolume(to level: Int) {
        lock.withLock { volume = level; announce("audio/getVolume") }
    }

    func focusTextField(_ focused: Bool, containing text: String = "") {
        lock.withLock {
            isFocused = focused
            _text = text
            announce("com.webos.service.ime/registerRemoteKeyboard")
        }
    }

    func setPower(_ state: String) {
        lock.withLock { power = state; announce("com.webos.service.tvpower/power/getPowerState") }
    }

    /// Answers a question that is still on the screen.
    func answerPrompt(_ accept: Bool) {
        lock.withLock { sessions.forEach { $0.answerPrompt(accept) } }
    }

    // MARK: Connections

    /// - Parameter path: The path part of the WebSocket URL.
    /// - Returns: Nil if the TV doesn't accept the connection.
    func connect(
        path: String, send: @escaping @Sendable (String) -> Void, close: @escaping @Sendable () -> Void
    ) -> Session? {
        lock.withLock {
            let isPointer = path.hasPrefix("/resources/")
            guard _isReachable, isPointer || path == "/" || path.isEmpty else { return nil }
            let session = Session(tv: self, isPointer: isPointer, send: send, close: close)
            sessions.append(session)
            return session
        }
    }

    func isConnected(_ session: Session) -> Bool { lock.withLock { sessions.contains { $0 === session } } }

    private func closeAll() { sessions.forEach { $0.end() } }

    private func announce(_ service: String) {
        guard let value = value(of: service) else { return }
        for session in sessions {
            for (id, uri) in session.subscriptions where uri == "ssap://" + service {
                session.reply(id, value.merging(["subscribed": true]) { $1 })
            }
        }
    }

    final class Session: @unchecked Sendable {
        fileprivate let isPointer: Bool
        fileprivate var subscriptions: [String: String] = [:]
        private unowned let tv: MockTV
        private let send: @Sendable (String) -> Void
        private let close: @Sendable () -> Void
        private var isRegistered = false
        private var permissions: Set<String> = []
        /// The registration that waits for the viewer.
        private var openPrompt: String?

        fileprivate init(
            tv: MockTV, isPointer: Bool, send: @escaping @Sendable (String) -> Void,
            close: @escaping @Sendable () -> Void
        ) {
            self.tv = tv
            self.isPointer = isPointer
            self.send = send
            self.close = close
        }

        /// The phone hung up.
        func closed() { tv.lock.withLock { tv.sessions.removeAll { $0 === self } } }

        fileprivate func end() {
            closed()
            close()
        }

        func receive(_ text: String) {
            tv.lock.withLock {
                if isPointer { return tv.receive(pointerFrame: text) }
                guard let message = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any],
                      let type = message["type"] as? String, let id = message["id"] as? String
                else { return }
                let payload = message["payload"] as? [String: Any] ?? [:]
                let uri = message["uri"] as? String ?? type
                tv._requests.append(Request(uri: uri, payload: MockTV.encode(payload)))
                switch type {
                case "hello": sayHello()
                case "register": register(id, payload)
                case "subscribe": subscribe(id, uri)
                case "request": handle(id, uri, payload)
                default: break
                }
            }
        }

        fileprivate func reply(_ id: String, _ payload: [String: Any], type: String = "response") {
            var payload = payload
            if type == "response", payload["returnValue"] == nil, payload["pairingType"] == nil {
                payload["returnValue"] = true
            }
            send(MockTV.encode(["type": type, "id": id, "payload": payload]))
        }

        private func fail(_ id: String, _ error: String) {
            send(MockTV.encode(["type": "error", "id": id, "error": error, "payload": [:] as [String: Any]]))
        }

        /// Like a real TV, this leaves out the ID. All other answers have it.
        private func sayHello() {
            send(MockTV.encode(["type": "hello", "payload": [
                "protocolVersion": 1, "deviceType": "tv", "deviceOS": "webOS", "deviceOSVersion": "8.2.1",
                "deviceOSReleaseVersion": "8.0.0", "deviceUUID": tv.uuid, "pairingTypes": ["PIN", "PROMPT", "COMBINED"],
            ] as [String: Any]]))
        }

        private func register(_ id: String, _ payload: [String: Any]) {
            let manifest = payload["manifest"] as? [String: Any] ?? [:]
            permissions = Set(manifest["permissions"] as? [String] ?? [])
            if tv._isStartingUp { return fail(id, "500 internal error") }
            if tv.refusesSignedManifest, manifest["signatures"] != nil {
                return fail(id, "403 forbidden: blacklisted certificate detected")
            }
            if let key = payload["client-key"] as? String, tv.knownKeys.contains(key) {
                return finishRegistration(id, key)
            }
            let method = payload["pairingType"] as? String ?? "PROMPT"
            openPrompt = id
            reply(id, ["pairingType": method, "returnValue": true])
            guard method == "PROMPT" else { return }
            switch tv.viewer {
            case .accepts: answerPrompt(true)
            case .declines: answerPrompt(false)
            case .looksAway: break
            }
        }

        fileprivate func answerPrompt(_ accept: Bool) {
            guard let id = openPrompt else { return }
            openPrompt = nil
            guard accept else { return fail(id, "403 User denied access") }
            finishRegistration(id, "key-\(UUID().uuidString)")
        }

        private func finishRegistration(_ id: String, _ key: String) {
            tv.knownKeys.insert(key)
            isRegistered = true
            reply(id, ["client-key": key], type: "registered")
        }

        private func subscribe(_ id: String, _ uri: String) {
            guard isRegistered else { return fail(id, "401 insufficient permissions (not registered)") }
            guard mayUse(uri) else { return fail(id, "401 insufficient permissions") }
            if uri.contains("btaudiosrc"), !tv.announcesHeadphones { return fail(id, "500 Application error") }
            guard let value = tv.value(of: String(uri.dropFirst("ssap://".count))) else {
                return fail(id, "404 no such service or method")
            }
            subscriptions[id] = uri
            reply(id, value.merging(["subscribed": true]) { $1 })
        }

        /// Real TVs check every service. Bluetooth is the one that remotes usually don't ask for.
        private func mayUse(_ uri: String) -> Bool {
            !uri.contains("btaudiosrc") || permissions.contains("CONTROL_BLUETOOTH")
        }

        private func handle(_ id: String, _ uri: String, _ payload: [String: Any]) {
            let service = String(uri.dropFirst("ssap://".count))
            if service == "system/getSystemInfo" {
                // Current firmware answers this only before registration.
                return isRegistered
                    ? fail(id, "401 insufficient permissions")
                    : reply(id, ["modelName": tv.model, "receiverType": "atsc"])
            }
            if service == "pairing/setPin" {
                guard let prompt = openPrompt, payload["pin"] as? String == tv.pin else {
                    return fail(id, "403 invalid pin")
                }
                reply(id, [:])
                openPrompt = prompt
                return answerPrompt(true)
            }
            guard isRegistered else { return fail(id, "401 insufficient permissions (not registered)") }
            guard mayUse(uri) else { return fail(id, "401 insufficient permissions") }
            if let value = tv.value(of: service) { return reply(id, value) }
            switch tv.perform(service, payload) {
            case .done(let result): reply(id, result)
            case .failed(let error): fail(id, error)
            case .refused(let text): reply(id, ["returnValue": false, "errorCode": -1, "errorText": text])
            case .poweredOff: tv.closeAll()
            }
        }
    }

    // MARK: Services

    private enum Outcome { case done([String: Any]), failed(String), refused(String), poweredOff }

    /// The current value of something that can also be subscribed to.
    private func value(of service: String) -> [String: Any]? {
        switch service {
        case "com.webos.service.tvpower/power/getPowerState" where hasPowerService:
            return ["state": power]
        case "audio/getVolume":
            return ["volumeStatus": ["volume": volume, "muteStatus": isMuted, "maxVolume": 100, "soundOutput": "tv_speaker"]]
        case "com.webos.applicationManager/getForegroundAppInfo":
            return ["appId": foregroundApp, "windowId": "", "processId": ""]
        case "com.webos.applicationManager/listLaunchPoints":
            return ["launchPoints": apps.map { id, title in
                ["id": id, "title": title, "icon": iconURL(id), "largeIcon": "/mnt/otncabi/\(id)/largeIcon.png"]
            }]
        case "tv/getExternalInputList":
            return ["devices": Self.inputs.map { id, label, app, connected in
                ["id": id, "label": label, "appId": app, "connected": connected, "port": 1] as [String: Any]
            }]
        case "com.webos.service.btaudiosrc/getPairedDevices":
            return ["devices": [[
                "address": Self.headphones.address, "name": Self.headphones.name, "type": "bt_audio",
                "state": _headphonesAreConnected ? "connected" : "disconnected",
            ]]]
        case "com.webos.service.ime/registerRemoteKeyboard":
            return ["currentWidget": ["focus": isFocused, "contentType": "text", "hiddenText": false]]
        case "com.webos.service.connectionmanager/getinfo":
            return [
                "wiredInfo": ["macAddress": "A0:B1:C2:D3:E4:F5"], "wifiInfo": ["macAddress": "A0:B1:C2:D3:E4:F6"],
                "p2pInfo": ["macAddress": "A2:B1:C2:D3:E4:F7"],
            ]
        default: return nil
        }
    }

    private func iconURL(_ id: String) -> String {
        baseURL.replacingOccurrences(of: "ws", with: "http", options: .anchored) + "/icons/\(id).png"
    }

    private func perform(_ service: String, _ payload: [String: Any]) -> Outcome {
        switch service {
        case "com.webos.service.networkinput/getPointerInputSocket":
            return .done(["socketPath": baseURL + "/resources/\(UUID().uuidString)/netinput.pointer.sock"])
        case "system.launcher/launch":
            let id = payload["id"] as? String ?? ""
            guard apps.contains(where: { $0.0 == id }) else { return .failed("500 Application error") }
            open(id)
            return .done(["id": id, "sessionId": "c2Vzc2lvbg=="])
        case "system.launcher/open":
            open("com.webos.app.browser")
            return .done(["id": "com.webos.app.browser"])
        case "tv/switchInput":
            guard let input = Self.inputs.first(where: { $0.0 == payload["inputId"] as? String }) else {
                return .refused("no such input")
            }
            open(input.2)
        case "audio/setVolume": volume = payload["volume"] as? Int ?? volume; announce("audio/getVolume")
        case "audio/setMute": isMuted = payload["mute"] as? Bool ?? isMuted; announce("audio/getVolume")
        case "com.webos.service.btaudiosrc/connect", "com.webos.service.btaudiosrc/disconnect":
            guard payload["address"] as? String == Self.headphones.address else { return .refused("no such device") }
            _headphonesAreConnected = service.hasSuffix("/connect") && headphonesAreInReach
            announce("com.webos.service.btaudiosrc/getPairedDevices")
        case "com.webos.service.apiadapter/audio/changeSoundOutput": break
        case "com.webos.service.ime/insertText":
            guard isFocused else { return .refused("no text field") }
            _text += payload["text"] as? String ?? ""
        case "com.webos.service.ime/deleteCharacters":
            guard isFocused else { return .refused("no text field") }
            _text = String(_text.dropLast(payload["count"] as? Int ?? 0))
        case "com.webos.service.ime/sendEnterKey":
            guard isFocused else { return .refused("no text field") }
        case "com.webos.service.tvpower/power/turnOffScreen" where hasPowerService: setPower("Screen Off")
        case "com.webos.service.tvpower/power/turnOnScreen" where hasPowerService: setPower("Active")
        case "com.webos.service.tv.power/turnOffScreen", "com.webos.service.tv.power/turnOnScreen": break
        case "system/turnOff" where ignoresTurnOff: break
        case "system/turnOff":
            power = "Active Standby"
            _isReachable = false
            return .poweredOff
        case "system/turnOn": setPower("Active")
        default: return .failed("404 no such service or method")
        }
        return .done([:])
    }

    /// What a Wake-on-LAN packet does.
    func wakeUp() {
        lock.withLock { _isReachable = true; power = "Active"; _wakeUps += 1 }
    }

    private func open(_ appID: String) {
        foregroundApp = appID
        announce("com.webos.applicationManager/getForegroundAppInfo")
    }

    private func receive(pointerFrame frame: String) {
        _pointerFrames.append(frame)
        switch frame {
        case "type:button\nname:VOLUMEUP\n\n": volume = min(volume + 1, 100); announce("audio/getVolume")
        case "type:button\nname:VOLUMEDOWN\n\n": volume = max(volume - 1, 0); announce("audio/getVolume")
        case "type:button\nname:MUTE\n\n": isMuted.toggle(); announce("audio/getVolume")
        case "type:button\nname:HOME\n\n": open("com.webos.app.home")
        default: break
        }
    }

    private static func encode(_ object: [String: Any]) -> String {
        let data = try! JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])
        return String(decoding: data, as: UTF8.self)
    }
}
