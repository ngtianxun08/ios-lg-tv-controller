import SwiftUI

/// What the user can adjust in Settings.
struct Preferences: DynamicProperty {
    @AppStorage("padSpeed") var padSpeed = 1.0
    @AppStorage("motionSpeed") var motionSpeed = 1.0
    /// Whether tilting the phone only moves the pointer while a finger rests on the screen.
    @AppStorage("holdsToMove") var holdsToMove = true
    @AppStorage("reversesScrolling") var reversesScrolling = false
    @AppStorage("vibrates") var vibrates = true
    @AppStorage("shortcuts") var shortcuts = ShortcutList()
}

/// The shortcuts as they are kept in the user's defaults.
struct ShortcutList: RawRepresentable {
    var items = Shortcut.defaults

    init() {}

    init?(rawValue: String) {
        guard let items = try? JSONDecoder().decode([Shortcut].self, from: Data(rawValue.utf8)) else { return nil }
        self.items = items
    }

    var rawValue: String {
        (try? JSONEncoder().encode(items)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }
}

@MainActor
enum Haptics {
    private static let generator = UIImpactFeedbackGenerator(style: .light)

    static func tap() {
        if Preferences().vibrates { generator.impactOccurred() }
    }
}
