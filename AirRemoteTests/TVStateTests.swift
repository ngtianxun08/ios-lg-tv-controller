import Foundation
import Testing
@testable import AirRemote

@Suite struct TVStateTests {
    @Test(arguments: [
        #"{"returnValue":true,"volumeStatus":{"volume":7,"muteStatus":true,"soundOutput":"tv_speaker"}}"#,
        #"{"returnValue":true,"scenario":"mastervolume_tv_speaker","volume":7,"muted":true}"#,
        #"{"returnValue":true,"volume":7,"mute":true}"#,
    ])
    func readsVolumeFromEveryFirmware(text: String) throws {
        var state = TVState()
        state.apply(volume: try JSON(parsing: text))
        #expect(state.volume == 7)
        #expect(state.isMuted)
    }

    @Test func soundbarsWithoutALevelShowNone() throws {
        var state = TVState()
        state.volume = 12
        state.apply(volume: ["volumeStatus": ["volume": .number(-1), "muteStatus": false]])
        #expect(state.volume == nil)
    }

    @Test(arguments: [
        (#"{"state":"Active"}"#, TVState.Power.on),
        (#"{"state":"Screen Saver"}"#, .on),
        (#"{"state":"Screen Off"}"#, .screenOff),
        (#"{"state":"Active","processing":"Request Power Off Logo"}"#, .off),
        (#"{"state":"Active","processing":"Request Screen Saver"}"#, .on),
        (#"{"state":"Active Standby"}"#, .off),
        (#"{"state":"Suspend"}"#, .off),
        (#"{}"#, .on),
    ])
    func readsPowerState(text: String, expected: TVState.Power) throws {
        var state = TVState()
        state.apply(power: try JSON(parsing: text))
        #expect(state.power == expected)
    }

    @Test func appListFollowsInstallsAndRemovals() throws {
        var state = TVState()
        state.apply(launchPoints: try JSON(parsing: """
            {"launchPoints":[
              {"id":"netflix","title":"Netflix","icon":"http://10.0.0.5:3000/resources/a/icon.png","largeIcon":"/mnt/otncabi/large.png"},
              {"id":"broken"}
            ]}
            """))
        #expect(state.apps == [TVApp(id: "netflix", title: "Netflix", icon: URL(string: "http://10.0.0.5:3000/resources/a/icon.png"))])

        state.apply(launchPoints: ["change": "added", "id": "plex", "title": "Plex"])
        #expect(state.apps.map(\.id) == ["netflix", "plex"])
        state.apply(launchPoints: ["change": "removed", "id": "netflix", "title": "Netflix"])
        #expect(state.apps.map(\.id) == ["plex"])
    }

    @Test func readsInputsAndKeyboardFocus() throws {
        var state = TVState()
        state.apply(inputs: ["devices": [
            ["id": "HDMI_1", "label": "PlayStation", "appId": "com.webos.app.hdmi1", "connected": true],
            ["id": "AV_1"],
        ]])
        #expect(state.inputs.map(\.title) == ["PlayStation", "AV 1"])
        #expect(state.inputs.map(\.isConnected) == [true, false])

        state.apply(keyboard: ["subscribed": true, "currentWidget": ["focus": true, "contentType": "text"]])
        #expect(state.isTextFieldFocused)
        state.apply(keyboard: ["focusChanged": true, "currentWidget": ["focus": false]])
        #expect(!state.isTextFieldFocused)
    }

    @Test func readsHeadphones() throws {
        var state = TVState()
        state.apply(bluetooth: ["subscribed": true, "devices": [
            ["address": "38:18:4c:00:00:01", "name": "WH-1000XM5", "type": "bt_audio", "state": "connected"],
            ["address": "38:18:4c:00:00:02", "name": "Kitchen", "type": "bt_audio", "state": "connecting"],
            ["address": "38:18:4c:00:00:03", "name": "Rear Speakers", "display": false],
        ]])
        #expect(state.bluetoothDevices.map(\.title) == ["WH-1000XM5", "Kitchen"])
        #expect(state.bluetoothDevices.map(\.isConnected) == [true, false])
    }

    @Test func wakeAddressesLeaveOutWiFiDirect() throws {
        let info = try JSON(parsing: """
            {"wiredInfo":{"macAddress":"a8:23:fe:00:00:01"},"wifiInfo":{"macAddress":"a8:23:fe:00:00:02"},
             "p2pInfo":{"macAddress":"a8:23:fe:00:00:03"}}
            """)
        #expect(info.macAddresses == ["a8:23:fe:00:00:01", "a8:23:fe:00:00:02"])
        #expect(JSON.object(["wiredInfo": ["macAddress": ""]]).macAddresses.isEmpty)
    }

    @Test func foundTVPrefersItsOwnIdentity() {
        let known = FoundTV(host: "10.0.0.5", hello: ["deviceUUID": "uuid-1", "deviceOSReleaseVersion": "9.2.0"], systemInfo: ["modelName": "OLED55C3PSA"])
        #expect((known.id, known.name) == ("uuid-1", "LG OLED55C3PSA"))
        let anonymous = FoundTV(host: "10.0.0.5", hello: [:], systemInfo: nil)
        #expect((anonymous.id, anonymous.name) == ("10.0.0.5", "LG TV"))
    }

    @Test func shortcutsSurviveBeingSaved() throws {
        let shortcuts = Shortcut.builtIn + [Shortcut("WH-1000XM5", .bluetooth("38:18:4c:00:00:01"))]
        let saved = try JSONEncoder().encode(shortcuts)
        #expect(try JSONDecoder().decode([Shortcut].self, from: saved) == shortcuts)
        #expect(Set(Shortcut.builtIn.map(\.id)).count == Shortcut.builtIn.count)
        #expect(Shortcut.defaults.count <= Shortcut.limit)
    }
}
