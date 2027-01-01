import Foundation
import Testing
@testable import AirRemote

@Suite(.serialized, .timeLimit(.minutes(1))) @MainActor
struct RemoteTests {
    let tv = MockTV()

    /// A remote that reaches `tv` directly, with nothing saved yet unless `paired`.
    private func makeRemote(paired: Bool = false, findHost: String? = nil) async throws -> Remote {
        let tv = tv
        let store = TVStore(defaults: UserDefaults(suiteName: "RemoteTests-\(UUID().uuidString)")!)
        let remote = Remote(
            connector: TVConnector { try tv.open($0) },
            sendWakeUp: { _ in tv.wakeUp() },
            findHost: { _ in findHost },
            store: store)
        if paired {
            remote.select(host: "10.0.0.7")
            try await expect { remote.status == .connected }
        }
        return remote
    }

    // MARK: Pairing

    @Test func pairsOnceTheViewerAccepts() async throws {
        tv.viewer = .looksAway
        let remote = try await makeRemote()
        defer { remote.suspend() }
        #expect(remote.status == .noTV)

        remote.select(host: "10.0.0.7")
        #expect(remote.status == .connecting)
        try await expect { remote.status == .awaitingApproval(.prompt) }
        #expect(remote.savedTVs.isEmpty)

        tv.answerPrompt(true)
        try await expect { remote.status == .connected }
        let saved = try #require(remote.savedTVs.first)
        #expect(saved.name == "LG OLED65C3PUA")
        #expect(saved.uuid == tv.uuid)
        #expect(saved.host == "10.0.0.7")
        #expect(saved.clientKey?.isEmpty == false)
        #expect(saved.macAddresses == ["A0:B1:C2:D3:E4:F5", "A0:B1:C2:D3:E4:F6"])
    }

    @Test func doesNotAskTwiceWhenTheUserComesBackWhileTheTVAsks() async throws {
        tv.viewer = .looksAway
        let remote = try await makeRemote()
        defer { remote.suspend() }
        remote.select(host: "10.0.0.7")
        try await expect { remote.status == .awaitingApproval(.prompt) }

        // The connection was kept, so there is nothing to resume.
        remote.resume()
        tv.answerPrompt(true)
        try await expect { remote.status == .connected }
        #expect(tv.registrations == 1)
    }

    @Test func remembersTheTVAndDoesNotAskAgain() async throws {
        let tv = tv
        let defaults = UserDefaults(suiteName: "RemoteTests-\(UUID().uuidString)")!
        func launch() -> Remote {
            Remote(
                connector: TVConnector { try tv.open($0) }, sendWakeUp: { _ in }, findHost: { _ in nil },
                store: TVStore(defaults: defaults))
        }
        let first = launch()
        first.select(host: "10.0.0.7")
        try await expect { first.status == .connected }
        first.suspend()

        tv.viewer = .looksAway
        let second = launch()
        defer { second.suspend() }
        #expect(second.status == .connecting)
        #expect(second.tv == first.tv)
        second.resume()
        try await expect { second.status == .connected }
        #expect(second.savedTVs.count == 1)
    }

    @Test func doesNotPesterAViewerWhoDeclined() async throws {
        tv.viewer = .declines
        let remote = try await makeRemote()
        remote.select(host: "10.0.0.7")
        try await expect { remote.status == .failed(.declined) }
        remote.suspend()
        remote.resume()
        try await Task.sleep(for: .seconds(1.5))
        #expect(tv.registrations == 1)
        #expect(remote.savedTVs.isEmpty)

        // Trying again is up to the user.
        tv.viewer = .accepts
        remote.retry()
        try await expect { remote.status == .connected }
        remote.suspend()
    }

    @Test func pairsWithACodeWhenTheTVsRemoteIsMissing() async throws {
        tv.viewer = .looksAway
        let remote = try await makeRemote()
        defer { remote.suspend() }
        remote.select(host: "10.0.0.7")
        try await expect { remote.status == .awaitingApproval(.prompt) }

        remote.pairWithPIN()
        try await expect { remote.status == .awaitingApproval(.pin) }
        remote.enter(pin: "0000")
        try await expect { remote.status == .failed(.wrongPIN) }

        remote.pairWithPIN()
        try await expect { remote.status == .awaitingApproval(.pin) }
        remote.enter(pin: tv.pin)
        try await expect { remote.status == .connected }
    }

    @Test func cancellingPairingForgetsTheTV() async throws {
        tv.viewer = .looksAway
        let remote = try await makeRemote()
        remote.select(host: "10.0.0.7")
        try await expect { remote.status == .awaitingApproval(.prompt) }
        remote.cancelPairing()
        #expect(remote.status == .noTV)
        #expect(remote.tv == nil)
        tv.answerPrompt(true)
        try await Task.sleep(for: .milliseconds(200))
        #expect(remote.status == .noTV)
    }

    @Test func pairsWithFirmwareThatRefusesTheOldCertificate() async throws {
        tv.refusesSignedManifest = true
        let remote = try await makeRemote(paired: true)
        defer { remote.suspend() }
        #expect(tv.registrations == 2)
    }

    @Test func connectsToTVsThatOnlyHaveTheOldPort() async throws {
        tv.baseURL = "ws://127.0.0.1:3000"
        let remote = try await makeRemote(paired: true)
        defer { remote.suspend() }
        remote.press(.home)
        try await expect { tv.pointerFrames == ["type:button\nname:HOME\n\n"] }
    }

    @Test func asksAgainWhenTheTVForgotThisPhone() async throws {
        let remote = try await makeRemote(paired: true)
        defer { remote.suspend() }
        let oldKey = remote.tv?.clientKey
        tv.viewer = .looksAway
        tv.forgetPhones()
        tv.dropConnections()
        try await expect { remote.status == .awaitingApproval(.prompt) }
        tv.answerPrompt(true)
        try await expect { remote.status == .connected }
        #expect(remote.tv?.clientKey != oldKey)
        #expect(remote.savedTVs.count == 1)
    }

    // MARK: Staying connected

    @Test func comesBackAfterADroppedConnection() async throws {
        let remote = try await makeRemote(paired: true)
        defer { remote.suspend() }
        tv.dropConnections()
        try await expect { remote.status == .connecting }
        try await expect { remote.status == .connected }
        remote.press(.ok)
        try await expect { tv.pointerFrames.last == "type:button\nname:ENTER\n\n" }
    }

    @Test func waitsForATVThatIsStillStartingUp() async throws {
        let remote = try await makeRemote(paired: true)
        defer { remote.suspend() }
        tv.isStartingUp = true
        tv.dropConnections()
        try await Task.sleep(for: .seconds(1.5))
        #expect(remote.status == .connecting)
        tv.isStartingUp = false
        try await expect { remote.status == .connected }
    }

    @Test func saysSoWhenTheTVIsGoneAndKeepsLooking() async throws {
        let remote = try await makeRemote(paired: true)
        defer { remote.suspend() }
        tv.isReachable = false
        try await expect { remote.status == .failed(.unreachable) }
        tv.isReachable = true
        try await expect { remote.status == .connected }
    }

    @Test func followsTheTVToANewAddress() async throws {
        let remote = try await makeRemote(paired: true, findHost: "10.0.0.99")
        defer { remote.suspend() }
        tv.host = "10.0.0.99"
        tv.dropConnections()
        try await expect(within: .seconds(10)) { remote.tv?.host == "10.0.0.99" && remote.status == .connected }
        #expect(remote.savedTVs.map(\.host) == ["10.0.0.99"])
    }

    @Test func doesNotAskAnotherTVAtTheSameAddress() async throws {
        let remote = try await makeRemote(paired: true)
        defer { remote.suspend() }
        let before = tv.registrations
        tv.uuid = "somebody-elses-tv"
        tv.dropConnections()
        try await expect { remote.status == .failed(.unreachable) }
        #expect(tv.registrations == before)
    }

    @Test func disconnectsInTheBackground() async throws {
        let remote = try await makeRemote(paired: true)
        remote.suspend()
        try await expect { remote.connection == nil }
        #expect(remote.status == .connecting)
        remote.resume()
        try await expect { remote.status == .connected }
        remote.suspend()
    }

    // MARK: Keys and pointer

    @Test func keysPressedRightAfterOpeningArrive() async throws {
        let remote = try await makeRemote(paired: true)
        remote.suspend()
        remote.resume()
        remote.press(.volumeUp)
        remote.click()
        try await expect { tv.pointerFrames == ["type:button\nname:VOLUMEUP\n\n", "type:click\n\n"] }
        try await expect { remote.state.volume == 13 }
        remote.suspend()
    }

    @Test func keepsMovesAndClicksInOrder() async throws {
        let remote = try await makeRemote(paired: true)
        defer { remote.suspend() }
        remote.movePointer(dx: 30, dy: -12)
        remote.movePointer(dx: 10, dy: 2)
        remote.click()
        remote.scroll(dx: 0, dy: 8)
        try await expect { tv.pointerFrames.count >= 3 }
        #expect(tv.pointerFrames == [
            "type:move\ndx:40\ndy:-10\ndown:0\n\n", "type:click\n\n", "type:scroll\ndx:0\ndy:8\n\n",
        ])
    }

    @Test func reopensAPointerSocketTheTVClosed() async throws {
        let remote = try await makeRemote(paired: true)
        defer { remote.suspend() }
        remote.press(.up)
        try await expect { tv.pointerFrames.count == 1 }
        tv.dropPointerSockets()
        remote.press(.down)
        try await expect { tv.pointerFrames.last == "type:button\nname:DOWN\n\n" }
        #expect(remote.status == .connected)
    }

    // MARK: State

    @Test func showsWhatTheTVIsDoing() async throws {
        let remote = try await makeRemote(paired: true)
        defer { remote.suspend() }
        try await expect { remote.state.apps.count == 12 && remote.state.inputs.count == 3 }
        try await expect { remote.state.volume == 12 && !remote.state.isMuted }
        tv.turnVolume(to: 30)
        try await expect { remote.state.volume == 30 }
        remote.launch("netflix", title: "Netflix")
        try await expect { remote.state.foregroundAppID == "netflix" }
        remote.show("HDMI_2", title: "PlayStation 5")
        try await expect { remote.state.foregroundAppID == "com.webos.app.hdmi2" }
        #expect(remote.notice == nil)
    }

    @Test func explainsWhatDidNotWork() async throws {
        let remote = try await makeRemote(paired: true)
        defer { remote.suspend() }
        remote.launch("made.up", title: "Made Up")
        try await expect { remote.notice == "Made Up isn't available on this TV." }
    }

    @Test func opensAWebSearch() async throws {
        let remote = try await makeRemote(paired: true)
        defer { remote.suspend() }
        remote.searchWeb(for: "cats & dogs")
        try await expect {
            tv.calls(to: "system.launcher/open") == [#"{"target":"https://www.google.com/search?q=cats%20%26%20dogs"}"#]
        }
    }

    @Test func opensTheListOfBluetoothDevices() async throws {
        let remote = try await makeRemote(paired: true)
        defer { remote.suspend() }
        remote.run(.bluetooth)
        try await expect { remote.state.foregroundAppID == "com.palm.app.settings" }
        #expect(tv.calls(to: "system.launcher/launch") == [
            #"{"id":"com.palm.app.settings","params":{"target":"Bluetooth"}}"#
        ])
        #expect(remote.notice == nil)
    }

    // MARK: Text

    @Test func typesAsTheUserTypes() async throws {
        let remote = try await makeRemote(paired: true)
        defer { remote.suspend() }
        tv.focusTextField(true)
        try await expect { remote.state.isTextFieldFocused }
        for text in ["h", "he", "hel", "helo", "hel", "hell", "hello", "hello w", "Hello world 👋🏽"] { remote.type(text) }
        try await expect { tv.text == "Hello world 👋🏽" }
        remote.submitText()
        try await expect { tv.calls(to: "com.webos.service.ime/sendEnterKey").count == 1 }

        // After Enter the phone starts with an empty field.
        remote.type("x")
        try await expect { tv.text == "Hello world 👋🏽x" }
    }

    @Test func saysWhenThereIsNothingToTypeInto() async throws {
        let remote = try await makeRemote(paired: true)
        defer { remote.suspend() }
        remote.type("hello")
        try await expect { remote.notice == "Select a text field on the TV first." }
    }

    // MARK: Power

    @Test func turnsOffAndOnAgain() async throws {
        let remote = try await makeRemote(paired: true)
        defer { remote.suspend() }
        remote.togglePower()
        #expect(remote.status == .off)
        try await expect { !tv.isOn }
        try await Task.sleep(for: .seconds(1.5))
        #expect(remote.status == .off)

        remote.togglePower()
        #expect(remote.status == .waking)
        try await expect { remote.status == .connected }
    }

    @Test func powerPressedWhileConnectingTurnsTheTVOff() async throws {
        let remote = try await makeRemote(paired: true)
        defer { remote.suspend() }
        remote.suspend()
        remote.resume()
        remote.togglePower()
        remote.togglePower()
        try await expect { !tv.isOn }
        #expect(remote.status == .off)
    }

    @Test func powerPressedWhileConnectingWakesATVThatIsOff() async throws {
        let remote = try await makeRemote(paired: true)
        defer { remote.suspend() }
        remote.suspend()
        tv.isReachable = false
        remote.resume()
        remote.togglePower()
        try await expect { remote.status == .connected }
        #expect(tv.wakeUps == 1)
        #expect(tv.isOn)
    }

    @Test func noticesWhenATVIgnoresTheRequestToTurnOff() async throws {
        tv.ignoresTurnOff = true
        let remote = try await makeRemote(paired: true)
        defer { remote.suspend() }
        remote.shutdownLimit = .seconds(1)
        remote.turnOff()
        #expect(remote.status == .off)
        try await Task.sleep(for: .milliseconds(500))
        #expect(remote.status == .off)
        try await expect { remote.status == .connected }
    }

    @Test func noticesWhenTheTVIsTurnedOffAndOnWithItsOwnRemote() async throws {
        let remote = try await makeRemote(paired: true)
        defer { remote.suspend() }
        try await expect { remote.state.apps.count == 12 }
        tv.setPower("Active Standby")
        try await expect { remote.status == .off }
        tv.setPower("Active")
        try await expect { remote.status == .connected }
    }

    @Test func wakesATVThatIsStillConnected() async throws {
        let remote = try await makeRemote(paired: true)
        defer { remote.suspend() }
        try await expect { remote.state.apps.count == 12 }
        tv.setPower("Active Standby")
        try await expect { remote.status == .off }
        remote.wake()
        try await expect { remote.status == .connected }
        #expect(tv.calls(to: "system/turnOn").count >= 1)
    }

    @Test func givesUpOnATVThatDoesNotWake() async throws {
        let tv = tv
        let store = TVStore(defaults: UserDefaults(suiteName: "RemoteTests-\(UUID().uuidString)")!)
        let remote = Remote(
            connector: TVConnector { try tv.open($0) }, sendWakeUp: { _ in }, findHost: { _ in nil }, store: store)
        remote.wakeLimit = .seconds(1)
        defer { remote.suspend() }
        remote.select(host: "10.0.0.7")
        try await expect { remote.status == .connected }
        tv.isReachable = false
        try await expect { remote.status != .connected }
        remote.wake()
        try await expect { remote.status == .off }
        #expect(remote.notice != nil)
    }

    @Test func switchesOnlyTheScreenOff() async throws {
        let remote = try await makeRemote(paired: true)
        defer { remote.suspend() }
        remote.setScreen(on: false)
        try await expect { remote.state.power == .screenOff }
        #expect(remote.status == .connected)
        remote.togglePower()
        try await expect { remote.state.power == .on }
        #expect(tv.isOn)
    }

    @Test func switchesTheScreenOffOnOlderTVs() async throws {
        tv.hasPowerService = false
        let remote = try await makeRemote(paired: true)
        defer { remote.suspend() }
        remote.setScreen(on: false)
        try await expect { remote.state.power == .screenOff }
        #expect(tv.calls(to: "com.webos.service.tv.power/turnOffScreen").count == 1)
        #expect(remote.notice == nil)
    }

    // MARK: Sound output

    @Test func sendsTheSoundToBluetoothAndBackToWhereItWent() async throws {
        tv.soundOutput = "external_arc"
        let remote = try await makeRemote(paired: true)
        defer { remote.suspend() }
        try await expect { remote.state.speaker == "external_arc" }
        #expect(!remote.isOn(.bluetoothSound))

        remote.run(.bluetoothSound)
        try await expect { remote.isOn(.bluetoothSound) }
        #expect(tv.soundOutput == "bt_soundbar")

        remote.run(.bluetoothSound)
        try await expect { !remote.isOn(.bluetoothSound) }
        #expect(tv.soundOutput == "external_arc")

        // Changing one's mind quickly must not look like missing headphones.
        try await Task.sleep(for: .seconds(2))
        #expect(remote.notice == nil)
        #expect(tv.calls(to: "system.launcher/launch").isEmpty)
    }

    @Test func opensTheListWhenNoBluetoothDeviceIsConnected() async throws {
        tv.headphonesAreConnected = false
        let remote = try await makeRemote(paired: true)
        defer { remote.suspend() }
        try await expect { remote.state.soundOutput == "tv_speaker" }
        remote.run(.bluetoothSound)
        try await expect { remote.notice == "No Bluetooth device is connected. Choose one on the TV." }
        try await expect { remote.state.foregroundAppID == "com.palm.app.settings" }
        #expect(!remote.isOn(.bluetoothSound))
    }

    @Test func saysSoWhenTheTVHasNoBluetooth() async throws {
        tv.hasBluetooth = false
        let remote = try await makeRemote(paired: true)
        defer { remote.suspend() }
        remote.run(.bluetoothSound)
        try await expect { remote.notice == "This TV can't send its sound to Bluetooth." }
        #expect(!remote.isOn(.bluetoothSound))
    }

    @Test func saysWhyTheTVStaysSilentAfterBluetooth() async throws {
        tv.soundOutput = "bt_soundbar"
        tv.turnVolume(to: 0)
        let remote = try await makeRemote(paired: true)
        defer { remote.suspend() }
        try await expect { remote.isOn(.bluetoothSound) && remote.state.volume == 0 }
        remote.run(.bluetoothSound)
        try await expect { remote.notice == "The sound is back on the TV, but its volume is 0." }
        #expect(tv.soundOutput == "tv_speaker")
    }

    // MARK: Several TVs

    @Test func forgettingTheCurrentTVDisconnects() async throws {
        let remote = try await makeRemote(paired: true)
        let saved = try #require(remote.tv)
        remote.forget(saved)
        #expect(remote.status == .noTV)
        #expect(remote.savedTVs.isEmpty)
        try await expect { remote.connection == nil }
    }
}

// MARK: - Reaching the mock TV without a network

extension MockTV {
    func open(_ url: URL) throws -> any MessageSocket {
        let host = host
        guard let ours = URL(string: baseURL), url.scheme == ours.scheme, url.port == ours.port,
              host == nil || url.host == host || url.host == ours.host
        else { throw SSAPError.closed }
        return try MockSocket(tv: self, path: url.path)
    }
}

private final class MockSocket: MessageSocket {
    let messages: AsyncStream<String>
    private let incoming: AsyncStream<String>.Continuation
    private let session: MockTV.Session
    private let tv: MockTV

    init(tv: MockTV, path: String) throws {
        let (messages, incoming) = AsyncStream.makeStream(of: String.self)
        guard let session = tv.connect(path: path, send: { incoming.yield($0) }, close: { incoming.finish() })
        else { throw SSAPError.closed }
        (self.messages, self.incoming, self.session, self.tv) = (messages, incoming, session, tv)
    }

    func send(_ text: String) async throws {
        guard tv.isConnected(session) else { throw SSAPError.closed }
        session.receive(text)
    }

    func ping() async throws {
        guard tv.isConnected(session) else { throw SSAPError.closed }
    }

    func close() {
        session.closed()
        incoming.finish()
    }
}
