import XCTest

/// Uses the app the way a person would, with a mock TV on the same network.
@MainActor
final class RemoteUITests: XCTestCase {
    private let tv = MockTV()
    private let tvName = "LG OLED65C3PUA"
    private var server: MockTVServer!
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        server = MockTVServer(tv: tv)
        try server.start()
        app = XCUIApplication()
    }

    override func tearDown() async throws { server.stop() }

    // MARK: Connecting

    func testFindsAndPairsATV() {
        tv.viewer = .looksAway
        launch(isPaired: false)
        waitFor(app.buttons["Find TV"])
        snapshot("01 Welcome")

        tap("Find TV")
        waitFor(element(startingWith: tvName, .button))
        snapshot("02 Choose a TV")
        element(startingWith: tvName, .button).tap()

        waitFor(element(startingWith: "Look at your TV"))
        snapshot("03 Approve on the TV")
        tv.answerPrompt(true)
        waitUntilConnected()

        // From now on it connects by itself.
        app.terminate()
        app.launchArguments = []
        app.launch()
        waitUntilConnected()
    }

    /// Whoever doesn't have the TV's remote may accept with another remote app on the same phone.
    func testKeepsAskingWhileAnotherAppIsOpen() {
        tv.viewer = .looksAway
        launch(isPaired: false)
        tap("Find TV")
        waitFor(element(startingWith: tvName, .button))
        element(startingWith: tvName, .button).tap()
        waitFor(element(startingWith: "Look at your TV"))

        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10))
        pause(8)
        tv.answerPrompt(true)
        pause(1)
        app.activate()
        waitUntilConnected()
        XCTAssertEqual(tv.registrations, 1, "The TV had to ask again.")
    }

    func testPairsWithACodeAtAnAddress() {
        tv.viewer = .declines
        launch(isPaired: false)
        tap("Find TV")
        type("127.0.0.1", into: app.textFields["IP Address"])
        tap("Connect")

        waitFor(app.buttons["Use a Code Instead"])
        snapshot("20 Declined")
        tap("Use a Code Instead")
        type("1234", into: app.textFields["Code"])
        snapshot("21 Code")
        tap("Connect")

        tap("Show a New Code")
        type(tv.pin, into: app.textFields["Code"])
        tap("Connect")
        waitUntilConnected()
    }

    func testSaysWhenTheTVIsGone() {
        launch(isPaired: true)
        tv.isReachable = false
        waitFor(app.buttons["Choose Another TV"], timeout: 40)
        snapshot("34 Unreachable")
        tv.isReachable = true
        waitUntilConnected()
    }

    // MARK: Controlling

    func testAirMouse() {
        launch(isPaired: true)
        choose("Air Mouse")
        tap("Pad")
        let pad = element("Touchpad")
        waitFor(pad)
        snapshot("04 Pad")
        drag(on: pad, from: (0.3, 0.6), to: (0.6, 0.4))
        wait { self.tv.pointerFrames.contains { $0.hasPrefix("type:move") } }
        pad.tap()
        wait { self.tv.pointerFrames.last == "type:click\n\n" }
        drag(on: pad, from: (0.98, 0.3), to: (0.98, 0.7))
        wait { self.tv.pointerFrames.last?.hasPrefix("type:scroll\ndx:0\ndy:") == true }
        pad.twoFingerTap()
        wait { self.tv.pointerFrames.last == "type:button\nname:BACK\n\n" }
        tap("Volume Up")
        wait { self.tv.level == 13 }

        tap("Netflix")
        wait { self.tv.foregroundAppID == "netflix" }

        tap("Movement")
        snapshot("05 Movement")
        element("Point with your iPhone").tap()
        wait { self.tv.pointerFrames.last == "type:click\n\n" }
        tap("Help")
        waitFor(element(startingWith: "Hold a finger on the screen"))
        snapshot("06 Help")
        tapBeside(height: 0.8)
        waitUntilGone(element(startingWith: "Hold a finger on the screen"))
    }

    func testSwipes() {
        launch(isPaired: true)
        choose("Air Mouse")
        tap("Swipe")
        let pad = element("Swipe Pad")
        waitFor(pad)
        snapshot("15 Swipe")
        pad.swipeUp()
        pad.swipeLeft()
        pad.tap()
        pad.swipeRight()
        pad.swipeDown()
        pad.twoFingerTap()
        pad.tap(withNumberOfTaps: 1, numberOfTouches: 3)
        let presses = ["UP", "LEFT", "ENTER", "RIGHT", "DOWN", "BACK", "HOME"].map { "type:button\nname:\($0)\n\n" }
        wait { self.tv.pointerFrames == presses }

        // Keeping the finger down goes on in the same direction.
        let start = pad.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        let end = pad.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .default, thenHoldForDuration: 2)
        wait { self.tv.pointerFrames.count >= presses.count + 5 }
        pause(0.5)
        let count = tv.pointerFrames.count
        pause(1)
        XCTAssertEqual(tv.pointerFrames.count, count, "It went on after the finger had left.")
        XCTAssertEqual(Set(tv.pointerFrames.dropFirst(presses.count)), ["type:button\nname:DOWN\n\n"])

        tap("Help")
        waitFor(element(startingWith: "Swipe to move the selection"))
        snapshot("16 Swipe Help")
    }

    func testKeys() {
        launch(isPaired: true)
        choose("Remote")
        tap("D-Pad")
        waitFor(app.buttons["OK"])
        snapshot("07 Remote")
        for key in ["Up", "Left", "OK", "Right", "Down"] { tapMiddle(of: app.buttons[key]) }
        let presses = ["UP", "LEFT", "ENTER", "RIGHT", "DOWN"].map { "type:button\nname:\($0)\n\n" }
        wait { self.tv.pointerFrames.suffix(5) == presses }

        // Holding it keeps turning the volume up.
        app.buttons["Volume Up"].press(forDuration: 2)
        wait { self.tv.level >= 16 }

        tap("Numbers")
        waitFor(app.buttons["7"])
        snapshot("08 Numbers")
        tap("7")
        wait { self.tv.pointerFrames.last == "type:button\nname:7\n\n" }
    }

    func testKeyboard() {
        launch(isPaired: true)
        tv.focusTextField(true)
        choose("Keyboard")
        waitFor(element("Typing on the TV"))
        type("blue planet", into: app.textFields.firstMatch)
        wait { self.tv.text == "blue planet" }
        snapshot("09 Keyboard")
        tap("Delete")
        wait { self.tv.text == "blue plane" }
    }

    func testAppsAndInputs() {
        launch(isPaired: true)
        choose("Apps")
        tap("Inputs")
        waitFor(element(startingWith: "PlayStation 5", .button))
        element(startingWith: "PlayStation 5", .button).tap()
        wait { self.tv.foregroundAppID == "com.webos.app.hdmi2" }
        snapshot("11 Inputs")

        // The title of the screen says "Apps", too.
        app.buttons.matching(NSPredicate(format: "label == 'Apps' AND identifier != 'mode'")).firstMatch.tap()
        tap("Spotify")
        wait { self.tv.foregroundAppID == "spotify-beehive" }
        snapshot("10 Apps")
    }

    func testTurnsTheScreenAndTheTVOffAndOn() throws {
        try server.listenForWakeUps()
        launch(isPaired: true)
        tap("Actions")
        waitFor(app.buttons["Screen Off"])
        snapshot("12 Actions")
        tap("Screen Off")
        wait { self.tv.calls(to: "com.webos.service.tvpower/power/turnOffScreen").count == 1 }
        // Let the app hear about it. It takes the next press as "screen on".
        pause(1)
        tap("Power")
        wait { self.tv.calls(to: "com.webos.service.tvpower/power/turnOnScreen").count == 1 }
        pause(1)

        tap("Power")
        waitFor(element(startingWith: "\(tvName) is off"))
        snapshot("14 Off")
        tap("Turn On")
        waitUntilConnected(timeout: 40)
        XCTAssertGreaterThan(tv.wakeUps, 0)
    }

    func testSwitchesTheSoundAndOpensTheListOfBluetoothDevices() {
        launch(isPaired: true)
        tap("Actions")
        tap("Sound to Bluetooth")
        wait { self.tv.soundOutput == "bt_soundbar" }
        tap("Actions")
        waitFor(app.buttons["Sound to TV"])
        snapshot("17 Sound")
        tap("Sound to TV")
        wait { self.tv.soundOutput == "tv_speaker" }

        tap("Actions")
        tap("Bluetooth Devices")
        wait { self.tv.foregroundAppID == "com.palm.app.settings" }
    }

    // MARK: Other screens

    func testSettingsInformationAndShortcuts() {
        launch(isPaired: true)
        tap("App Settings")
        waitFor(app.navigationBars["Settings"])
        snapshot("30 Settings")
        tap("Done")

        tap("TV Information")
        waitFor(app.navigationBars["Information"])
        element(startingWith: "The TV doesn't turn on").tap()
        snapshot("31 Information")
        tap("Done")

        tap("Edit Shortcuts")
        waitFor(app.navigationBars["Shortcuts"])
        waitFor(element(startingWith: "Add Bluetooth"))
        snapshot("32 Shortcuts")
        tap("Done")
    }

    func testVoice() {
        launch(isPaired: true)
        tap("Voice")
        // Speech recognition and the microphone.
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0..<2 {
            let allow = springboard.buttons.matching(NSPredicate(format: "label IN {'Allow', 'OK'}")).firstMatch
            if allow.waitForExistence(timeout: 5) { allow.tap() }
        }
        let microphone = app.buttons.matching(NSPredicate(format: "label IN {'Listen', 'Stop Listening'}")).firstMatch
        waitFor(microphone)
        snapshot("33 Voice")
        tapBeside()
        waitUntilGone(microphone)
    }

    // MARK: Helpers

    /// - Parameter isPaired: Whether the TV has approved this phone before.
    private func launch(isPaired: Bool, line: UInt = #line) {
        var saved = Data()
        if isPaired {
            tv.approve("key")
            saved = Data("""
                [{"uuid": "\(tv.uuid)", "name": "\(tvName)", "host": "127.0.0.1", "clientKey": "key", \
                "macAddresses": ["A0:B1:C2:D3:E4:F5"]}]
                """.utf8)
        }
        // Takes the place of the TVs the app has saved.
        app.launchArguments = ["-savedTVs", "<\(saved.map { String(format: "%02x", $0) }.joined())>"]
        app.launch()
        if isPaired { waitUntilConnected(line: line) }
    }

    private func waitUntilConnected(timeout: TimeInterval = 20, line: UInt = #line) {
        let status = NSPredicate(format: "label == 'App Settings' AND value == 'Connected'")
        waitFor(app.buttons.matching(status).firstMatch, timeout: timeout, line: line)
    }

    private func choose(_ mode: String, line: UInt = #line) {
        tap("mode", line: line)
        tap(mode, line: line)
    }

    private func tap(_ button: String, line: UInt = #line) {
        let button = app.buttons[button].firstMatch
        waitFor(button, line: line)
        button.tap()
    }

    private func element(_ label: String) -> XCUIElement {
        app.descendants(matching: .any)[label].firstMatch
    }

    /// Texts that belong together are read as one, so only the first may be known.
    private func element(startingWith start: String, _ type: XCUIElement.ElementType = .any) -> XCUIElement {
        app.descendants(matching: type).matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    private func type(_ text: String, into field: XCUIElement, line: UInt = #line) {
        waitFor(field, line: line)
        field.tap()
        field.typeText(text)
    }

    private func drag(on element: XCUIElement, from start: (x: Double, y: Double), to end: (x: Double, y: Double)) {
        let end = element.coordinate(withNormalizedOffset: CGVector(dx: end.x, dy: end.y))
        element.coordinate(withNormalizedOffset: CGVector(dx: start.x, dy: start.y))
            .press(forDuration: 0.05, thenDragTo: end)
    }

    /// Where a finger would go. `tap()` picks a corner of keys that aren't rectangles, which belongs to another key.
    private func tapMiddle(of element: XCUIElement) {
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    /// Closes a popover or a small sheet by tapping what is behind it.
    /// - Parameter height: A place it doesn't cover, from 0 at the top of the screen to 1 at the bottom.
    private func tapBeside(height: Double = 0.17) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: height)).tap()
    }

    private func waitFor(_ element: XCUIElement, timeout: TimeInterval = 20, line: UInt = #line) {
        if !element.waitForExistence(timeout: timeout) { fail("\(element) didn't appear.", line: line) }
    }

    private func waitUntilGone(_ element: XCUIElement, line: UInt = #line) {
        if !element.waitForNonExistence(timeout: 10) { fail("\(element) is still there.", line: line) }
    }

    private func wait(line: UInt = #line, for condition: () -> Bool) {
        let deadline = Date(timeIntervalSinceNow: 15)
        while !condition(), deadline.timeIntervalSinceNow > 0 { pause(0.05) }
        if !condition() { fail("Timed out.", line: line) }
    }

    private func pause(_ duration: TimeInterval) {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: duration))
    }

    private func fail(_ problem: String, line: UInt) {
        snapshot("failure at line \(line)")
        XCTFail("""
            \(problem) The TV was asked for \(tv.requests.suffix(12)) and got \(tv.pointerFrames.suffix(12)).
            On screen:\n\(app.debugDescription)
            """, line: line)
    }

    private func snapshot(_ name: String) {
        // Let animations finish.
        pause(0.6)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
