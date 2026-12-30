import Foundation

/// What to do with something the user said.
enum VoiceCommand: Hashable, Sendable {
    case press(RemoteKey, times: Int)
    case setVolume(Int)
    case setMuted(Bool)
    case launch(TVApp)
    case show(TVInput)
    case turnOff
    case screenOff
    /// Not a command. The words themselves are what the user wants on the TV.
    case text(String)

    init(_ spoken: String, apps: [TVApp], inputs: [TVInput]) {
        let original = spoken.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        let words = original.lowercased()

        if let command = Self.fixed[words] {
            self = command
        } else if let level = Self.volumeLevel(in: words) {
            self = .setVolume(level)
        } else if let text = Self.dropping(["type ", "search for ", "search "], from: original) {
            self = .text(text)
        } else {
            let opener = Self.dropping(["open ", "launch ", "start ", "go to ", "switch to ", "watch "], from: original)
            let name = Self.normalized(opener ?? original)
            if let input = inputs.first(where: { Self.normalized($0.title) == name || Self.normalized($0.id) == name }) {
                self = .show(input)
            } else if let app = Self.app(named: name, in: apps, allowPartial: opener != nil) {
                self = .launch(app)
            } else {
                self = .text(original)
            }
        }
    }

    private static let fixed: [String: VoiceCommand] = {
        var commands: [String: VoiceCommand] = [
            "mute": .setMuted(true), "unmute": .setMuted(false),
            "turn off": .turnOff, "turn off the tv": .turnOff, "turn the tv off": .turnOff, "power off": .turnOff,
            "screen off": .screenOff, "turn off the screen": .screenOff, "turn the screen off": .screenOff,
        ]
        let keys: [(RemoteKey, Int, [String])] = [
            (.volumeUp, 3, ["volume up", "louder", "turn it up", "turn up the volume", "turn the volume up"]),
            (.volumeDown, 3, ["volume down", "quieter", "turn it down", "turn down the volume", "turn the volume down"]),
            (.channelUp, 1, ["channel up", "next channel"]),
            (.channelDown, 1, ["channel down", "previous channel"]),
            (.play, 1, ["play", "resume"]), (.pause, 1, ["pause"]), (.stop, 1, ["stop"]),
            (.rewind, 1, ["rewind"]), (.fastForward, 1, ["fast forward"]),
            (.home, 1, ["home", "go home"]), (.back, 1, ["back", "go back"]), (.exit, 1, ["exit"]),
            (.ok, 1, ["ok", "okay", "select", "enter"]),
            (.up, 1, ["up"]), (.down, 1, ["down"]), (.left, 1, ["left"]), (.right, 1, ["right"]),
        ]
        for (key, times, phrases) in keys {
            for phrase in phrases { commands[phrase] = .press(key, times: times) }
        }
        return commands
    }()

    /// "volume 20", "set the volume to 20"
    private static func volumeLevel(in words: String) -> Int? {
        let parts = words.split(separator: " ")
        guard parts.contains("volume"), let level = parts.last.flatMap({ Int($0) }), (0...100).contains(level),
              parts.dropLast().allSatisfy({ ["set", "the", "volume", "to", "at"].contains($0) })
        else { return nil }
        return level
    }

    private static func dropping(_ prefixes: [String], from text: String) -> String? {
        for prefix in prefixes where text.lowercased().hasPrefix(prefix) {
            return String(text.dropFirst(prefix.count))
        }
        return nil
    }

    /// Speech recognition writes "Disney plus" and "HDMI one" where the TV says "Disney+" and "HDMI 1".
    private static func normalized(_ name: String) -> String {
        let spelled = name.lowercased()
            .replacingOccurrences(of: "+", with: " plus")
            .replacingOccurrences(of: "_", with: " ")
        let digits = ["one": "1", "two": "2", "three": "3", "four": "4"]
        return spelled.split(separator: " ").map { digits[String($0)] ?? String($0) }.joined()
    }

    private static func app(named name: String, in apps: [TVApp], allowPartial: Bool) -> TVApp? {
        guard !name.isEmpty else { return nil }
        return apps.first { normalized($0.title) == name }
            ?? (allowPartial ? apps.first { normalized($0.title).hasPrefix(name) } : nil)
            ?? (allowPartial ? apps.first { normalized($0.title).contains(name) } : nil)
    }
}
