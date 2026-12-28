/// A button in the row at the top of the remote.
struct Shortcut: Codable, Hashable, Identifiable, Sendable {
    enum Action: Codable, Hashable, Sendable {
        case key(RemoteKey)
        case app(String)
        case input(String)
        /// Headphones or a speaker, by Bluetooth address.
        case bluetooth(String)
        case power
        case screenOff
    }

    var title: String
    var action: Action

    var id: Action { action }

    init(_ title: String, _ action: Action) {
        self.title = title
        self.action = action
    }

    init(_ app: TVApp) { self.init(app.title, .app(app.id)) }
    init(_ input: TVInput) { self.init(input.title, .input(input.id)) }
    init(_ device: BluetoothDevice) { self.init(device.title, .bluetooth(device.id)) }

    /// Shown instead of the title. Apps and inputs are recognised by name.
    var symbol: String? {
        switch action {
        case .key(let key): key.symbol
        case .app, .input: nil
        case .bluetooth: "headphones"
        case .power: "power"
        case .screenOff: "moon"
        }
    }

    static let settings = Shortcut("Settings", .app("com.palm.app.settings"))
    static let netflix = Shortcut("Netflix", .app("netflix"))
    static let browser = Shortcut("Web Browser", .app("com.webos.app.browser"))
    static let youTube = Shortcut("YouTube", .app("youtube.leanback.v4"))
    static let power = Shortcut("Power", .power)
    static let screenOff = Shortcut("Screen Off", .screenOff)

    static let defaults = [settings, netflix, browser, youTube, power]

    /// How many fit in the row with a comfortable tap target.
    static let limit = 5

    /// Choices that exist on every TV, connected or not.
    static let builtIn: [Shortcut] = defaults + [screenOff] + [
        RemoteKey.home, .back, .quickSettings, .mute, .volumeDown, .volumeUp, .play, .pause,
        .channelDown, .channelUp, .guide, .captions, .inputPicker,
    ].map { Shortcut($0.title, .key($0)) }
}
