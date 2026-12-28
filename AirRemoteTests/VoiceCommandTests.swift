import Testing
@testable import AirRemote

@Suite struct VoiceCommandTests {
    private static let netflix = TVApp(id: "netflix", title: "Netflix")
    private static let disney = TVApp(id: "disney", title: "Disney+")
    private static let prime = TVApp(id: "amazon", title: "Prime Video")
    private static let hdmi = TVInput(device: ["id": "HDMI_1", "label": "HDMI 1"])!
    private static let console = TVInput(device: ["id": "HDMI_2", "label": "PlayStation"])!

    private func understand(_ spoken: String) -> VoiceCommand {
        VoiceCommand(spoken, apps: [Self.netflix, Self.disney, Self.prime], inputs: [Self.hdmi, Self.console])
    }

    @Test(arguments: [
        ("Volume up", VoiceCommand.press(.volumeUp, times: 3)),
        ("Mute.", .setMuted(true)),
        ("unmute", .setMuted(false)),
        ("Set the volume to 20", .setVolume(20)),
        ("volume 8", .setVolume(8)),
        ("turn off the TV", .turnOff),
        ("Turn off the screen", .screenOff),
        ("Go back", .press(.back, times: 1)),
        ("Open Netflix", .launch(netflix)),
        ("netflix", .launch(netflix)),
        ("watch disney plus", .launch(disney)),
        ("open prime", .launch(prime)),
        ("switch to HDMI one", .show(hdmi)),
        ("PlayStation", .show(console)),
        ("search for cooking shows", .text("cooking shows")),
        ("Type Hello World", .text("Hello World")),
    ])
    func understandsCommands(spoken: String, expected: VoiceCommand) {
        #expect(understand(spoken) == expected)
    }

    @Test(arguments: ["prime numbers", "volume of a sphere", "volume 500", "stranger things", "up in the air"])
    func everythingElseIsText(spoken: String) {
        #expect(understand(spoken) == .text(spoken))
    }

    @Test func worksBeforeTheAppListHasLoaded() {
        #expect(VoiceCommand("open Netflix", apps: [], inputs: []) == .text("open Netflix"))
    }
}
