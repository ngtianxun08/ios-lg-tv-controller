import Foundation

/// One message of SSAP, the JSON protocol LG webOS TVs speak over a WebSocket.
struct SSAPMessage: Hashable, Sendable {
    enum Kind: String, Sendable {
        case hello, register, registered, request, response, subscribe, unsubscribe, error
    }

    var kind: Kind
    var id: String
    var uri: String?
    var payload: JSON?
    /// The TV's error text, for example `404 no such service or method`.
    var error: String?

    init(_ kind: Kind, id: String, uri: String? = nil, payload: JSON? = nil, error: String? = nil) {
        self.kind = kind
        self.id = id
        self.uri = uri
        self.payload = payload
        self.error = error
    }

    /// Returns nil for anything that isn't a message we understand. One odd
    /// message must not take the connection down.
    init?(text: String) {
        guard let json = try? JSON(parsing: text),
              let kind = json["type"]?.string.flatMap(Kind.init(rawValue:))
        else { return nil }
        let id = json["id"]?.string ?? json["id"]?.int.map(String.init) ?? ""
        self.init(kind, id: id, uri: json["uri"]?.string, payload: json["payload"], error: json["error"]?.string)
    }

    var text: String {
        var members: [String: JSON] = ["type": .string(kind.rawValue), "id": .string(id)]
        if let uri { members["uri"] = .string(uri) }
        if let payload { members["payload"] = payload }
        if let error { members["error"] = .string(error) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        // Encoding a JSON value can't fail: every case maps to a JSON type.
        return String(decoding: try! encoder.encode(JSON.object(members)), as: UTF8.self)
    }

    /// The payload of a successful response. Throws when the TV reported a failure.
    func result() throws -> JSON {
        let payload = payload ?? [:]
        if kind == .error {
            throw SSAPError.refused(error ?? "Unknown error")
        }
        if payload["returnValue"]?.bool == false, payload["subscribed"]?.bool != true {
            throw SSAPError.refused(payload["errorText"]?.string ?? error ?? "The TV refused the request")
        }
        return payload
    }
}

enum SSAPError: Error, Hashable {
    /// The TV answered with an error.
    case refused(String)
    case timedOut
    case closed

    /// The TV's firmware doesn't have this service, so asking again won't help.
    var isMissingService: Bool {
        if case .refused(let text) = self { text.hasPrefix("404") } else { false }
    }
}

/// The TV services this app calls.
enum SSAPURI {
    static let systemInfo = "ssap://system/getSystemInfo"
    static let turnOff = "ssap://system/turnOff"
    static let turnOn = "ssap://system/turnOn"
    static let powerState = "ssap://com.webos.service.tvpower/power/getPowerState"
    static let screenOff = "ssap://com.webos.service.tvpower/power/turnOffScreen"
    static let screenOn = "ssap://com.webos.service.tvpower/power/turnOnScreen"
    static let screenOffLegacy = "ssap://com.webos.service.tv.power/turnOffScreen"
    static let screenOnLegacy = "ssap://com.webos.service.tv.power/turnOnScreen"
    static let connectionInfo = "ssap://com.webos.service.connectionmanager/getinfo"
    static let pointerSocket = "ssap://com.webos.service.networkinput/getPointerInputSocket"
    static let setPIN = "ssap://pairing/setPin"
    static let volume = "ssap://audio/getVolume"
    static let setVolume = "ssap://audio/setVolume"
    static let setMute = "ssap://audio/setMute"
    static let setSoundOutput = "ssap://com.webos.service.apiadapter/audio/changeSoundOutput"
    static let bluetoothDevices = "ssap://com.webos.service.btaudiosrc/getPairedDevices"
    static let connectBluetooth = "ssap://com.webos.service.btaudiosrc/connect"
    static let disconnectBluetooth = "ssap://com.webos.service.btaudiosrc/disconnect"
    static let foregroundApp = "ssap://com.webos.applicationManager/getForegroundAppInfo"
    static let launchPoints = "ssap://com.webos.applicationManager/listLaunchPoints"
    static let launch = "ssap://system.launcher/launch"
    static let open = "ssap://system.launcher/open"
    static let inputs = "ssap://tv/getExternalInputList"
    static let switchInput = "ssap://tv/switchInput"
    static let keyboard = "ssap://com.webos.service.ime/registerRemoteKeyboard"
    static let insertText = "ssap://com.webos.service.ime/insertText"
    static let deleteCharacters = "ssap://com.webos.service.ime/deleteCharacters"
    static let enterKey = "ssap://com.webos.service.ime/sendEnterKey"
}
