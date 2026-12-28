/// Buttons the TV accepts. Raw values are the names webOS uses.
enum RemoteKey: String, Codable, Hashable, Sendable, CaseIterable {
    case up = "UP", down = "DOWN", left = "LEFT", right = "RIGHT", ok = "ENTER"
    case back = "BACK", home = "HOME", exit = "EXIT", quickSettings = "MENU", info = "INFO"
    case volumeUp = "VOLUMEUP", volumeDown = "VOLUMEDOWN", mute = "MUTE"
    case channelUp = "CHANNELUP", channelDown = "CHANNELDOWN", guide = "GUIDE", channelList = "LIST"
    case play = "PLAY", pause = "PAUSE", stop = "STOP", rewind = "REWIND", fastForward = "FASTFORWARD"
    case red = "RED", green = "GREEN", yellow = "YELLOW", blue = "BLUE"
    case captions = "CC", inputPicker = "INPUT_HUB", dash = "DASH"
    case zero = "0", one = "1", two = "2", three = "3", four = "4"
    case five = "5", six = "6", seven = "7", eight = "8", nine = "9"

    static let digits: [RemoteKey] = [.zero, .one, .two, .three, .four, .five, .six, .seven, .eight, .nine]

    var title: String {
        switch self {
        case .up: "Up"
        case .down: "Down"
        case .left: "Left"
        case .right: "Right"
        case .ok: "OK"
        case .back: "Back"
        case .home: "Home"
        case .exit: "Exit"
        case .quickSettings: "Quick Settings"
        case .info: "Info"
        case .volumeUp: "Volume Up"
        case .volumeDown: "Volume Down"
        case .mute: "Mute"
        case .channelUp: "Channel Up"
        case .channelDown: "Channel Down"
        case .guide: "Guide"
        case .channelList: "Channel List"
        case .play: "Play"
        case .pause: "Pause"
        case .stop: "Stop"
        case .rewind: "Rewind"
        case .fastForward: "Fast Forward"
        case .red: "Red"
        case .green: "Green"
        case .yellow: "Yellow"
        case .blue: "Blue"
        case .captions: "Subtitles"
        case .inputPicker: "Inputs"
        case .dash: "Dash"
        default: rawValue
        }
    }

    /// The SF Symbol for this key. Digits have none and show their title.
    var symbol: String? {
        switch self {
        case .up: "chevron.up"
        case .down: "chevron.down"
        case .left: "chevron.left"
        case .right: "chevron.right"
        case .back: "arrow.uturn.backward"
        case .home: "house"
        case .exit: "xmark"
        case .quickSettings: "slider.horizontal.3"
        case .info: "info.circle"
        case .volumeUp: "speaker.plus"
        case .volumeDown: "speaker.minus"
        case .mute: "speaker.slash"
        case .channelUp: "chevron.up.square"
        case .channelDown: "chevron.down.square"
        case .guide: "calendar"
        case .channelList: "list.bullet"
        case .play: "play"
        case .pause: "pause"
        case .stop: "stop"
        case .rewind: "backward"
        case .fastForward: "forward"
        case .red, .green, .yellow, .blue: "circle.fill"
        case .captions: "captions.bubble"
        case .inputPicker: "rectangle.on.rectangle"
        case .dash: "minus"
        default: nil
        }
    }

    /// Whether holding the key down should repeat it, as on a real remote.
    var repeats: Bool {
        switch self {
        case .up, .down, .left, .right, .volumeUp, .volumeDown, .channelUp, .channelDown: true
        default: false
        }
    }
}
