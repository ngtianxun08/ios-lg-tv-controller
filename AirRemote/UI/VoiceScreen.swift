import SwiftUI

/// Listens to a command or to text for the TV.
struct VoiceScreen: View {
    @Environment(Remote.self) private var remote
    @Environment(\.dismiss) private var dismiss
    @State private var listener = SpeechListener()
    @State private var result: String?

    var body: some View {
        VStack(spacing: 22) {
            Button {
                Task { await toggle() }
            } label: {
                Image(systemName: listener.state == .listening ? "waveform" : "mic.fill")
                    .font(.system(size: 34, weight: .medium))
                    .symbolEffect(.variableColor.iterative, isActive: listener.state == .listening)
                    .foregroundStyle(Theme.ink)
                    .frame(width: 92, height: 92)
                    .background(Theme.raisedIndigo, in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(listener.state == .listening ? "Stop Listening" : "Listen")

            Text(message)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .contentTransition(.opacity)
            if listener.state == .denied {
                Link("Open Settings", destination: URL(string: UIApplication.openSettingsURLString)!)
            } else if result == nil {
                Text("“Volume up”, “Open Netflix”, “HDMI 1”, “Turn off”.\nAnything else is typed or searched for on the TV.")
                    .font(.footnote)
                    .foregroundStyle(Theme.faintInk)
            }
        }
        .multilineTextAlignment(.center)
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.ignoresSafeArea())
        .presentationDetents([.height(320), .medium])
        .presentationDragIndicator(.visible)
        .task { await listener.start() }
        .task(id: listener.transcript) {
            // A pause means the user has finished.
            guard !listener.transcript.isEmpty, (try? await Task.sleep(for: .seconds(1.3))) != nil else { return }
            await finish()
        }
        .onDisappear { listener.stop() }
    }

    private var message: String {
        if let result { return result }
        switch listener.state {
        case .denied: return "Allow the microphone and speech recognition to control your TV by voice."
        case .unavailable: return "Speech recognition isn't available right now."
        case .idle, .listening: return listener.transcript.isEmpty ? "Say something" : listener.transcript
        }
    }

    private func toggle() async {
        if listener.state != .listening {
            result = nil
            await listener.start()
        } else if listener.transcript.isEmpty {
            listener.stop()
        } else {
            await finish()
        }
    }

    private func finish() async {
        guard result == nil else { return }
        listener.stop()
        let command = VoiceCommand(listener.transcript, apps: remote.state.apps, inputs: remote.state.inputs)
        remote.run(command)
        Haptics.tap()
        result = describe(command)
        try? await Task.sleep(for: .seconds(1.2))
        // Unless the user has started another command.
        if result != nil { dismiss() }
    }

    private func describe(_ command: VoiceCommand) -> String {
        switch command {
        case .press(let key, _): key.title
        case .setVolume(let level): "Volume \(level)"
        case .setMuted(let isMuted): isMuted ? "Muted" : "Unmuted"
        case .launch(let app): "Opening \(app.title)"
        case .show(let input): "Switching to \(input.title)"
        case .turnOff: "Turning off"
        case .screenOff: "Screen off"
        case .text(let text): remote.state.isTextFieldFocused ? "Typing “\(text)”" : "Searching for “\(text)”"
        }
    }
}
