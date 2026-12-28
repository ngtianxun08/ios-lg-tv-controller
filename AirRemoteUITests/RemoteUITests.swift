import XCTest

/// Uses the app the way a person would, with a mock TV on the same network.
@MainActor
final class RemoteUITests: XCTestCase {
    private let tv = MockTV()
    private var server: MockTVServer!
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        server = MockTVServer(tv: tv)
        try await server.start()
        app = XCUIApplication()
        // Start without the TVs from earlier tests.
        app.launchArguments = ["-savedTVs", ""]
    }

    override func tearDown() async throws { server.stop() }

    // MARK: Tests

    func testFindsPairsAndControlsATV() async throws {
        try await server.listenForWakeUps()
        tv.viewer = .looksAway
        app.launch()
        waitFor(app.buttons["Find TV"])
        snapshot("01 Welcome")

        app.buttons["Find TV"].tap()
        waitFor(app.staticTexts["LG OLED65C3PUA"])
        snapshot("02 Choose a TV")
        app.staticTexts["LG OLED65C3PUA"].tap()

        waitFor(app.staticTexts["Look at your TV"])
        snapshot("03 Approve on the TV")
        tv.answerPrompt(true)

        // Air Mouse
        let pad = element("Touchpad")
        waitFor(pad)
        snapshot("04 Pad")
        drag(on: pad, from: (0.3, 0.6), to: (0.6, 0.4))
        wait { self.tv.pointerFrames.contains { $0.hasPrefix("type:move") } }
        pad.tap()
        wait { self.tv.pointerFrames.last == "type:click\n\n" }
        drag(on: pad, from: (0.98, 0.3), to: (0.98, 0.7))
        wait { self.tv.pointerFrames.last?.hasPrefix("type:scroll\ndx:0\ndy:") == true }
        element("Volume Up").tap()
        wait { self.tv.level == 13 }

        app.buttons["Netflix"].tap()
        wait { self.tv.foregroundAppID == "netflix" }

        app.buttons["Movement"].tap()
        snapshot("05 Movement")
        app.buttons["Help"].tap()
        snapshot("06 Help")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.02)).tap()

        // Remote
        choose("Remote")
        waitFor(app.buttons["OK"])
        snapshot("07 Remote")
        for key in ["Up", "Left", "OK", "Right", "Down"] { app.buttons[key].tap() }
        let presses = ["UP", "LEFT", "ENTER", "RIGHT", "DOWN"].map { "type:button\nname:\($0)\n\n" }
        wait { self.tv.pointerFrames.suffix(5) == presses }
        app.buttons["Volume Up"].press(forDuration: 1.5)
        wait { self.tv.level >= 18 }
        app.buttons["Numbers"].tap()
        snapshot("08 Numbers")
        app.buttons["7"].tap()
        wait { self.tv.pointerFrames.last == "type:button\nname:7\n\n" }

        // Keyboard
        tv.focusTextField(true)
        choose("Keyboard")
        waitFor(app.textFields.firstMatch)
        app.textFields.firstMatch.typeText("blue planet")
        wait { self.tv.text == "blue planet" }
        snapshot("09 Keyboard")
        app.buttons["Delete"].firstMatch.tap()
        wait { self.tv.text == "blue plane" }

        // Apps
        choose("Apps")
        waitFor(app.buttons["Spotify"])
        app.buttons["Spotify"].tap()
        wait { self.tv.foregroundAppID == "spotify-beehive" }
        snapshot("10 Apps")
        app.buttons["Inputs"].firstMatch.tap()
        app.buttons.containing(.staticText, identifier: "PlayStation 5").firstMatch.tap()
        wait { self.tv.foregroundAppID == "com.webos.app.hdmi2" }
        snapshot("11 Inputs")

        // Actions
        app.buttons["Actions"].tap()
        waitFor(app.buttons["Screen Off"])
        snapshot("12 Actions")
        app.buttons["Screen Off"].tap()
        wait { self.tv.calls(to: "com.webos.service.tvpower/power/turnOffScreen").count == 1 }

        // Power
        app.buttons["Power"].tap()
        wait { self.tv.calls(to: "com.webos.service.tvpower/power/turnOnScreen").count == 1 }
        wait { self.tv.isOn }
        // Let the app hear about it. Otherwise it takes the next press as another "screen on".
        snapshot("13 Screen on again")
        app.buttons["Power"].tap()
        waitFor(app.staticTexts["LG OLED65C3PUA is off"])
        snapshot("14 Off")
        app.buttons["Turn On"].tap()
        waitFor(app.buttons["Spotify"], timeout: 30)
        XCTAssertTrue(tv.isOn)

        // Opening the app again connects by itself.
        app.terminate()
        app.launchArguments = []
        app.launch()
        waitFor(app.buttons["Spotify"])
    }

    func testPairsWithACodeAtAnAddress() {
        tv.viewer = .declines
        app.launch()
        app.buttons["Find TV"].tap()
        let address = app.textFields["IP Address"]
        waitFor(address)
        address.tap()
        address.typeText("127.0.0.1")
        app.buttons["Connect"].tap()

        waitFor(app.buttons["Use a Code Instead"])
        snapshot("20 Declined")
        app.buttons["Use a Code Instead"].tap()
        waitFor(app.textFields["Code"])
        app.textFields["Code"].typeText("1234")
        snapshot("21 Code")
        app.buttons["Connect"].tap()

        waitFor(app.buttons["Show a New Code"])
        app.buttons["Show a New Code"].tap()
        waitFor(app.textFields["Code"])
        app.textFields["Code"].typeText(tv.pin)
        app.buttons["Connect"].tap()
        wait { self.element("Touchpad").exists || self.app.buttons["Spotify"].exists || self.app.buttons["OK"].exists }
    }

    func testOtherScreens() {
        app.launch()
        app.buttons["Find TV"].tap()
        waitFor(app.staticTexts["LG OLED65C3PUA"])
        app.staticTexts["LG OLED65C3PUA"].tap()
        wait { self.tv.registrations == 1 }

        app.buttons["App Settings"].tap()
        waitFor(app.navigationBars["Settings"])
        snapshot("30 Settings")
        app.navigationBars.buttons["Done"].tap()

        app.buttons["TV Information"].tap()
        waitFor(app.navigationBars["Information"])
        app.staticTexts["The TV doesn't turn on"].tap()
        snapshot("31 Information")
        app.navigationBars.buttons["Done"].tap()

        app.buttons["Edit Shortcuts"].tap()
        waitFor(app.navigationBars["Shortcuts"])
        snapshot("32 Shortcuts")
        app.navigationBars.buttons["Done"].tap()

        app.buttons["Voice"].tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0..<2 {
            for title in ["Allow", "OK"] where springboard.buttons[title].waitForExistence(timeout: 3) {
                springboard.buttons[title].tap()
            }
        }
        snapshot("33 Voice")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.66))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.99)))

        tv.isReachable = false
        waitFor(app.buttons["Choose Another TV"], timeout: 30)
        snapshot("34 Unreachable")
    }

    // MARK: Helpers

    private func choose(_ mode: String) {
        app.buttons["mode"].tap()
        let item = app.buttons[mode].firstMatch
        waitFor(item)
        item.tap()
    }

    private func element(_ label: String) -> XCUIElement {
        app.descendants(matching: .any)[label].firstMatch
    }

    private func drag(on element: XCUIElement, from start: (Double, Double), to end: (Double, Double)) {
        element.coordinate(withNormalizedOffset: CGVector(dx: start.0, dy: start.1))
            .press(forDuration: 0.05, thenDragTo: element.coordinate(withNormalizedOffset: CGVector(dx: end.0, dy: end.1)))
    }

    private func waitFor(_ element: XCUIElement, timeout: TimeInterval = 15, line: UInt = #line) {
        if element.waitForExistence(timeout: timeout) { return }
        snapshot("failure at line \(line)")
        XCTFail("\(element) didn't appear. On screen:\n\(app.debugDescription)", line: line)
    }

    private func wait(line: UInt = #line, for condition: () -> Bool) {
        let deadline = Date(timeIntervalSinceNow: 10)
        while !condition(), deadline.timeIntervalSinceNow > 0 { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05)) }
        if condition() { return }
        snapshot("failure at line \(line)")
        XCTFail("""
            Timed out. The TV was asked for \(tv.requests.suffix(12)) and got \(tv.pointerFrames.suffix(12)).
            On screen:\n\(app.debugDescription)
            """, line: line)
    }

    private func snapshot(_ name: String) {
        // Let animations finish.
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.6))
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
