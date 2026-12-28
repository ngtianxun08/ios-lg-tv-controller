import SwiftUI

/// Fills the panel while there is no TV to control and says what to do about it.
struct StatusPanel: View {
    @Environment(Remote.self) private var remote
    @Environment(\.openURL) private var openURL
    let chooseTV: () -> Void

    private var name: String { remote.tv?.name ?? "your TV" }

    var body: some View {
        GeometryReader { panel in
            // Scrolls only when it has to, for example while the keyboard is open on a small phone.
            ScrollView { message.frame(minHeight: panel.size.height) }
                .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var message: some View {
        VStack(spacing: 14) {
            switch remote.status {
            case .noTV:
                text("tv", "Find your LG TV", "Your iPhone and the TV need to be on the same Wi-Fi network.")
                Button("Find TV", action: chooseTV).buttonStyle(RaisedButtonStyle())

            case .connecting, .connected:
                ProgressView().controlSize(.large)
                text(nil, "Connecting to \(name)", "This takes a moment.")
                Button("Cancel") { remote.cancelPairing() }.buttonStyle(QuietButtonStyle())

            case .awaitingApproval(.prompt):
                text(
                    "tv.badge.wifi", "Look at your TV",
                    "Choose Accept on the TV to let this iPhone control it. If its remote isn't at hand, use a code.")
                Button("Use a Code Instead") { remote.pairWithPIN() }.buttonStyle(QuietButtonStyle())
                Button("Cancel") { remote.cancelPairing() }.buttonStyle(QuietButtonStyle())

            case .awaitingApproval(.pin):
                PINEntry()

            case .waking:
                ProgressView().controlSize(.large)
                text(nil, "Turning on \(name)", "This can take up to half a minute.")

            case .off:
                text("power", "\(name) is off", nil)
                turnOnButton
                Button("Choose Another TV", action: chooseTV).buttonStyle(QuietButtonStyle())

            case .failed(let error):
                failure(error)
            }
        }
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private func failure(_ error: ConnectionError) -> some View {
        switch error {
        case .unreachable, .notReady:
            text("wifi.exclamationmark", "Can't reach \(name)", "It may be off, or on another network than your iPhone.")
            turnOnButton
            Button("Choose Another TV", action: chooseTV).buttonStyle(QuietButtonStyle())
        case .localNetworkDenied:
            text(
                "network.slash", "Allow local network access",
                "Air Remote reaches your TV over Wi-Fi. Turn on Local Network for it in Settings.")
            Button("Open Settings") { openURL(URL(string: UIApplication.openSettingsURLString)!) }
                .buttonStyle(RaisedButtonStyle())
        case .declined:
            text("hand.raised", "The TV didn't allow it", "Try again and choose Accept on the TV within two minutes.")
            Button("Try Again") { remote.retry() }.buttonStyle(RaisedButtonStyle())
            Button("Use a Code Instead") { remote.pairWithPIN() }.buttonStyle(QuietButtonStyle())
            Button("Choose Another TV", action: chooseTV).buttonStyle(QuietButtonStyle())
        case .wrongPIN:
            text("number", "That code wasn't right", "The TV will show a new one.")
            Button("Show a New Code") { remote.pairWithPIN() }.buttonStyle(RaisedButtonStyle())
            Button("Cancel") { remote.cancelPairing() }.buttonStyle(QuietButtonStyle())
        case .refused(let reason):
            text(
                "xmark.octagon", "The TV refused to connect",
                "Check that LG Connect Apps is on in the TV's network settings.\n\n\(reason)")
            Button("Try Again") { remote.retry() }.buttonStyle(RaisedButtonStyle())
            Button("Use a Code Instead") { remote.pairWithPIN() }.buttonStyle(QuietButtonStyle())
        }
    }

    /// The TV's network address is only known after connecting once.
    @ViewBuilder private var turnOnButton: some View {
        if remote.tv?.macAddresses.isEmpty == false {
            Button("Turn On") { remote.wake() }.buttonStyle(RaisedButtonStyle())
        }
    }

    private func text(_ symbol: String?, _ title: String, _ detail: String?) -> some View {
        VStack(spacing: 8) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 44, weight: .light))
                    .foregroundStyle(Theme.lavender)
                    .padding(.bottom, 6)
                    .accessibilityHidden(true)
            }
            Text(title).font(.title3.weight(.semibold)).foregroundStyle(Theme.ink)
            if let detail { Text(detail).font(.subheadline).foregroundStyle(Theme.faintInk) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .padding(.bottom, 6)
    }
}

/// Asks for the code the TV is showing.
private struct PINEntry: View {
    @Environment(Remote.self) private var remote
    @State private var pin = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(spacing: 14) {
            Text("Enter the code on your TV").font(.title3.weight(.semibold)).foregroundStyle(Theme.ink)
            TextField("Code", text: $pin)
                .font(.title.monospacedDigit().weight(.semibold))
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .multilineTextAlignment(.center)
                .focused($isFocused)
                .padding(.vertical, 10)
                .background(Theme.key, in: .rect(cornerRadius: 14))
                .frame(maxWidth: 240)
            HStack(spacing: 12) {
                Button("Cancel") { remote.cancelPairing() }.buttonStyle(QuietButtonStyle())
                Button("Connect") { remote.enter(pin: pin) }
                    .buttonStyle(RaisedButtonStyle())
                    .disabled(pin.isEmpty)
                    .opacity(pin.isEmpty ? 0.5 : 1)
            }
        }
        .onAppear { isFocused = true }
    }
}
