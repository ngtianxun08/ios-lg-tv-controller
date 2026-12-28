import SwiftUI

/// The bar at the top: settings and connection status, the current mode, and actions.
struct Header: View {
    @Environment(Remote.self) private var remote
    @Binding var mode: Mode
    @Binding var sheet: Sheet?

    var body: some View {
        HStack(spacing: 2) {
            Button { sheet = .settings } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 17, weight: .medium))
                    .frame(width: 34, height: 34)
                    .background(Theme.raisedIndigo, in: .circle)
                    .overlay(alignment: .topTrailing) {
                        Circle()
                            .fill(remote.status.color)
                            .stroke(Theme.background, lineWidth: 1.5)
                            .frame(width: 14, height: 14)
                            .offset(x: 3, y: -2)
                    }
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("App Settings")
            .accessibilityValue(remote.status.title)

            Menu {
                Picker("Mode", selection: $mode) {
                    ForEach(Mode.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(mode.title)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Image(systemName: "chevron.down").font(.footnote.weight(.bold)).accessibilityHidden(true)
                }
                .frame(minHeight: 44)
            }
            .accessibilityIdentifier("mode")

            Spacer(minLength: 0)

            iconButton("info.circle", "TV Information") { sheet = .info }
            iconButton("mic", "Voice") { sheet = .voice }
            ActionsMenu()
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.lavender)
        .padding(.leading, 9)
        .padding(.trailing, 12)
        .frame(height: 60)
        .background {
            UnevenRoundedRectangle(bottomLeadingRadius: 34, bottomTrailingRadius: 34, style: .continuous)
                .fill(Theme.background)
                .shadow(color: .white.opacity(0.13), radius: 9, y: 4)
                .ignoresSafeArea(edges: .top)
        }
        .zIndex(1)
    }

    private func iconButton(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .medium))
                .frame(width: 42, height: 44)
                .contentShape(.rect)
        }
        .accessibilityLabel(title)
    }
}

/// Things to do from anywhere in the app.
struct ActionsMenu: View {
    @Environment(Remote.self) private var remote

    var body: some View {
        Menu {
            ControlGroup {
                key(.volumeDown)
                key(.mute)
                key(.volumeUp)
            }
            .menuActionDismissBehavior(.disabled)
            Section {
                key(.home)
                key(.back)
                key(.quickSettings)
                key(.captions)
            }
            if !remote.state.inputs.isEmpty {
                Menu("Inputs", systemImage: "rectangle.on.rectangle") {
                    ForEach(remote.state.inputs) { input in
                        Button(input.title) { remote.show(input.id, title: input.title) }
                    }
                }
            }
            if !remote.state.bluetoothDevices.isEmpty {
                Menu("Bluetooth", systemImage: "headphones") {
                    ForEach(remote.state.bluetoothDevices) { device in
                        Button { remote.run(Shortcut(device)) } label: {
                            Text(device.title)
                            if device.isConnected { Text("Connected") }
                        }
                    }
                }
            }
            Section {
                let isScreenOff = remote.state.power == .screenOff
                Button(isScreenOff ? "Screen On" : "Screen Off", systemImage: isScreenOff ? "sun.max" : "moon") {
                    remote.setScreen(on: isScreenOff)
                }
                if remote.status == .off {
                    Button("Turn On", systemImage: "power") { remote.wake() }
                } else {
                    Button("Turn Off", systemImage: "power", role: .destructive) { remote.turnOff() }
                }
            }
        } label: {
            HStack(spacing: 7) {
                Text("ACTIONS").font(.footnote.weight(.semibold))
                Image(systemName: "chevron.down").font(.caption2.weight(.bold)).foregroundStyle(Theme.lavender)
            }
            .fixedSize()
        }
        .menuStyle(.button)
        .buttonStyle(RaisedButtonStyle())
        .menuOrder(.fixed)
        .accessibilityLabel("Actions")
    }

    private func key(_ key: RemoteKey) -> some View {
        Button(key.title, systemImage: key.symbol ?? "circle") { remote.press(key) }
    }
}

extension Remote.Status {
    var title: String {
        switch self {
        case .noTV: "No TV selected"
        case .connecting: "Connecting"
        case .awaitingApproval: "Waiting for the TV"
        case .connected: "Connected"
        case .waking: "Turning on"
        case .off: "TV is off"
        case .failed: "Not connected"
        }
    }

    var color: Color {
        switch self {
        case .connected: Color(hex: 0x6CC48A)
        case .connecting, .awaitingApproval, .waking: Color(hex: 0xE3B261)
        case .noTV, .off, .failed: Color(hex: 0xDB615C)
        }
    }
}
