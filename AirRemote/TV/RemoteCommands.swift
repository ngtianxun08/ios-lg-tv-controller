import Foundation

/// Everything the user can ask the TV to do.
extension Remote {
    // MARK: Pointer and keys

    func press(_ key: RemoteKey) {
        perform { $0.pointer.push(.press(key)) }
    }

    func click() {
        perform { $0.pointer.push(.click) }
    }

    // Movement isn't kept for later: it only makes sense while the user sees the pointer.
    func movePointer(dx: Double, dy: Double) {
        guard status == .connected else { return }
        connection?.pointer.push(.move(dx: dx, dy: dy))
    }

    func scroll(dx: Double, dy: Double) {
        guard status == .connected else { return }
        connection?.pointer.push(.scroll(dx: dx, dy: dy))
    }

    // MARK: Apps and inputs

    func launch(_ appID: String, title: String) {
        request(SSAPURI.launch, ["id": .string(appID)], orNotice: "\(title) isn't available on this TV.")
    }

    func show(_ inputID: String, title: String) {
        request(SSAPURI.switchInput, ["inputId": .string(inputID)], orNotice: "The TV couldn't switch to \(title).")
    }

    /// Opens the TV's list of Bluetooth devices, where the user connects one. Current TVs don't let the app do that.
    func openBluetoothDevices() {
        request(
            SSAPURI.launch, ["id": "com.palm.app.settings", "params": ["target": "Bluetooth"]],
            orNotice: "The TV couldn't open its Bluetooth devices.")
    }

    func searchWeb(for query: String) {
        var search = URLComponents(string: "https://www.google.com/search")!
        search.queryItems = [URLQueryItem(name: "q", value: query)]
        request(
            SSAPURI.open, ["target": .string(search.url!.absoluteString)],
            orNotice: "The TV couldn't open its web browser.")
    }

    // MARK: Sound

    func setVolume(_ level: Int) {
        request(SSAPURI.setVolume, ["volume": .number(Double(level))], orNotice: "The volume can't be set on this TV.")
    }

    func setMuted(_ muted: Bool) {
        request(SSAPURI.setMute, ["mute": .bool(muted)], orNotice: "The sound can't be muted on this TV.")
    }

    /// Sends the sound to Bluetooth headphones, or back to where it went before.
    func setSound(onBluetooth: Bool) {
        perform { connection in
            self.soundSwitch?.cancel()
            self.soundSwitch = Task {
                do {
                    let output = onBluetooth ? TVState.bluetooth : self.state.speaker
                    try await connection.client.request(SSAPURI.setSoundOutput, ["output": .string(output)])
                    // Without headphones, the TV accepts this, too, but goes back to its speakers at once.
                    try await Task.sleep(for: .seconds(1.5))
                    if onBluetooth, self.state.soundOutput != nil, !self.state.isOnBluetooth {
                        self.notice = "No Bluetooth device is connected. Choose one on the TV."
                        self.openBluetoothDevices()
                    } else if !onBluetooth, self.state.volume == 0 {
                        // TVs remember a volume for every output.
                        self.notice = "The sound is back on the TV, but its volume is 0."
                    }
                } catch SSAPError.refused {
                    self.notice = onBluetooth
                        ? "This TV can't send its sound to Bluetooth." : "The TV couldn't switch its sound."
                } catch {
                    // The connection is gone, or the user has switched again.
                }
            }
        }
    }

    // MARK: Text

    /// Makes the text field on the TV contain `text`.
    func type(_ text: String) {
        perform { $0.keyboard.update(to: text) }
    }

    func deleteBackward() {
        perform { $0.keyboard.deleteBackward() }
    }

    func submitText() {
        perform { $0.keyboard.submit() }
    }

    // MARK: Power

    /// Turns the TV on or off, whichever it isn't.
    func togglePower() {
        switch status {
        case .connected where state.power == .screenOff:
            setScreen(on: true)
        case .connected:
            turnOff()
        case .connecting:
            guard powerPress == nil else { return }
            powerPress = Task {
                // Whether this means on or off depends on the TV. One that is on answers quickly.
                let deadline = ContinuousClock.now + .seconds(2)
                while status == .connecting, ContinuousClock.now < deadline {
                    try? await Task.sleep(for: .milliseconds(50))
                }
                powerPress = nil
                if status == .connecting { wake() } else { togglePower() }
            }
        case .off, .failed:
            wake()
        case .noTV, .awaitingApproval, .waking:
            break
        }
    }

    func turnOff() {
        perform { connection in
            // Many TVs switch off before they answer, so don't wait for it.
            Task { try? await connection.client.request(SSAPURI.turnOff) }
            self.shutdown?.cancel()
            self.shutdown = Task {
                try? await Task.sleep(for: self.shutdownLimit)
                if !Task.isCancelled { await self.finishShutdown() }
            }
            self.setPower(.off)
        }
    }

    /// Corrects the display if the TV ignored the request to turn off.
    private func finishShutdown() async {
        shutdown = nil
        guard let connection else { return }
        let power = try? await connection.client.request(SSAPURI.powerState)
        receive(power ?? [:], from: connection) { $0.apply(power: $1) }
    }

    /// Switches the picture off while the sound keeps playing.
    func setScreen(on: Bool) {
        perform { connection in
            Task {
                do {
                    let payload: JSON = ["standbyMode": "active"]
                    do {
                        try await connection.client.request(on ? SSAPURI.screenOn : SSAPURI.screenOff, payload)
                    } catch let error as SSAPError where error.isMissingService {
                        try await connection.client.request(
                            on ? SSAPURI.screenOnLegacy : SSAPURI.screenOffLegacy, payload)
                    }
                    self.setPower(on ? .on : .screenOff)
                } catch {
                    self.notice = "This TV can't switch only its screen off."
                }
            }
        }
    }

    private func setPower(_ power: TVState.Power) {
        var updated = state
        updated.power = power
        update(updated)
    }

    // MARK: Shortcuts and voice

    func run(_ shortcut: Shortcut) {
        switch shortcut.action {
        case .key(let key): press(key)
        case .app(let id): launch(id, title: shortcut.title)
        case .input(let id): show(id, title: shortcut.title)
        case .bluetooth: openBluetoothDevices()
        case .bluetoothSound: setSound(onBluetooth: !isOn(shortcut))
        case .power: togglePower()
        case .screenOff: setScreen(on: isOn(shortcut))
        }
    }

    /// Whether the shortcut has switched something on that it switches off next time.
    func isOn(_ shortcut: Shortcut) -> Bool {
        switch shortcut.action {
        case .bluetoothSound: state.isOnBluetooth
        case .screenOff: state.power == .screenOff
        case .key, .app, .input, .bluetooth, .power: false
        }
    }

    func run(_ command: VoiceCommand) {
        switch command {
        case .press(let key, let times): for _ in 0..<times { press(key) }
        case .setVolume(let level): setVolume(level)
        case .setMuted(let muted): setMuted(muted)
        case .launch(let app): launch(app.id, title: app.title)
        case .show(let input): show(input.id, title: input.title)
        case .turnOff: turnOff()
        case .screenOff: setScreen(on: false)
        case .text(let text): state.isTextFieldFocused ? type(text) : searchWeb(for: text)
        }
    }

    private func request(_ uri: String, _ payload: JSON, orNotice notice: String) {
        perform { connection in
            Task {
                do {
                    try await connection.client.request(uri, payload)
                } catch SSAPError.refused {
                    self.notice = notice
                } catch {
                    // The connection is gone. The status already says so.
                }
            }
        }
    }
}
