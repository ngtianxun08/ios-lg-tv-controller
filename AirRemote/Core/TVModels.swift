import Foundation

/// A TV this phone controls.
struct SavedTV: Codable, Hashable, Identifiable, Sendable {
    /// The TV's own identifier. It stays the same when the router gives the TV a
    /// new address. Some TVs don't report one.
    var uuid: String?
    var name: String
    var host: String
    /// Issued by the TV when its viewer approves this phone. Only useful on the
    /// TV's own network.
    var clientKey: String?
    /// Needed to switch the TV on again.
    var macAddresses: [String] = []

    var id: String { uuid ?? host }
}

/// A TV that answered on this network.
struct FoundTV: Hashable, Identifiable, Sendable {
    static let unknownName = "LG TV"

    var uuid: String?
    var name: String
    var host: String

    var id: String { uuid ?? host }

    init(host: String, hello: JSON, systemInfo: JSON?) {
        self.host = host
        uuid = hello["deviceUUID"]?.string
        name = systemInfo?["modelName"]?.string.map { "LG \($0)" } ?? Self.unknownName
    }
}

struct TVApp: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var title: String
    var icon: URL?

    init(id: String, title: String, icon: URL? = nil) {
        self.id = id
        self.title = title
        self.icon = icon
    }

    init?(launchPoint: JSON) {
        guard let id = launchPoint["id"]?.string, let title = launchPoint["title"]?.string else { return nil }
        // `largeIcon` is sometimes a path on the TV's own disk. Only a URL can be loaded.
        let icon = ["largeIcon", "icon"].lazy
            .compactMap { launchPoint[$0]?.string }
            .first { $0.hasPrefix("http") }
        self.init(id: id, title: title, icon: icon.flatMap(URL.init(string:)))
    }
}

struct TVInput: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var title: String
    /// The app webOS reports as running while this input is showing.
    var appID: String?
    var isConnected: Bool

    init?(device: JSON) {
        guard let id = device["id"]?.string else { return nil }
        self.id = id
        title = device["label"]?.string ?? id.replacingOccurrences(of: "_", with: " ")
        appID = device["appId"]?.string
        isConnected = device["connected"]?.bool ?? false
    }
}

/// Headphones or a speaker that was paired with the TV.
struct BluetoothDevice: Hashable, Identifiable, Sendable {
    /// Its Bluetooth address.
    var id: String
    var title: String
    var isConnected: Bool

    init?(device: JSON) {
        // The TV hides some devices from its own menu, too.
        guard let id = device["address"]?.string, device["display"]?.bool != false else { return nil }
        self.id = id
        title = device["name"]?.string ?? id
        isConnected = device["state"]?.string == "connected"
    }
}

/// What the TV last told us about itself.
struct TVState: Hashable, Sendable {
    enum Power: Hashable, Sendable { case on, screenOff, off }

    var power = Power.on
    /// Nil when the sound goes to equipment that doesn't report a level.
    var volume: Int?
    var isMuted = false
    var foregroundAppID: String?
    var apps: [TVApp] = []
    var inputs: [TVInput] = []
    var bluetoothDevices: [BluetoothDevice] = []
    /// Whether a text field on the TV is waiting for input.
    var isTextFieldFocused = false

    mutating func apply(volume payload: JSON) {
        // Newer firmware nests the values and names the mute flag differently.
        let status = payload["volumeStatus"] ?? payload
        volume = status["volume"]?.int.flatMap { $0 < 0 ? nil : $0 }
        isMuted = ["muteStatus", "muted", "mute"].lazy.compactMap { status[$0]?.bool }.first ?? isMuted
    }

    mutating func apply(power payload: JSON) {
        // The TV announces a shutdown in `processing` while `state` still says "Active".
        let processing = payload["processing"]?.string?.lowercased() ?? ""
        let isShuttingDown = ["power off", "active standby", "suspend"].contains { processing.contains($0) }
        switch payload["state"]?.string {
        case "Power Off", "Suspend", "Active Standby": power = .off
        case _ where isShuttingDown: power = .off
        case "Screen Off": power = .screenOff
        default: power = .on
        }
    }

    mutating func apply(launchPoints payload: JSON) {
        if let list = payload["launchPoints"]?.array {
            apps = list.compactMap(TVApp.init(launchPoint:))
        } else if let id = payload["id"]?.string {
            // Later updates describe the one app that was installed, changed or removed.
            apps.removeAll { $0.id == id }
            if payload["change"]?.string != "removed", let app = TVApp(launchPoint: payload) { apps.append(app) }
        }
    }

    mutating func apply(inputs payload: JSON) {
        guard let devices = payload["devices"]?.array else { return }
        inputs = devices.compactMap(TVInput.init(device:))
    }

    mutating func apply(bluetooth payload: JSON) {
        guard let devices = payload["devices"]?.array else { return }
        bluetoothDevices = devices.compactMap(BluetoothDevice.init(device:))
    }

    mutating func apply(keyboard payload: JSON) {
        isTextFieldFocused = payload["currentWidget"]?["focus"]?.bool ?? false
    }
}

extension JSON {
    /// The MAC addresses in a `connectionmanager/getinfo` response. Wi-Fi Direct
    /// is left out because the TV doesn't wake on it.
    var macAddresses: [String] {
        ["wiredInfo", "wifiInfo"]
            .compactMap { self[$0]?["macAddress"]?.string }
            .filter { MagicPacket.bytes(for: $0) != nil }
    }
}
