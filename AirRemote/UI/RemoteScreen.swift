import SwiftUI

/// The ways to control the TV, chosen from the title of the screen.
enum Mode: String, CaseIterable, Identifiable {
    case airMouse, keys, keyboard, apps

    var id: Self { self }

    var title: String {
        switch self {
        case .airMouse: "Air Mouse"
        case .keys: "Remote"
        case .keyboard: "Keyboard"
        case .apps: "Apps"
        }
    }

    var symbol: String {
        switch self {
        case .airMouse: "cursorarrow.motionlines"
        case .keys: "dpad"
        case .keyboard: "keyboard"
        case .apps: "square.grid.2x2"
        }
    }
}

enum Sheet: Identifiable {
    case settings, info, voice, shortcuts, tvs

    var id: Self { self }
}

struct RemoteScreen: View {
    @Environment(Remote.self) private var remote
    @AppStorage("mode") private var mode = Mode.airMouse
    @State private var sheet: Sheet?

    var body: some View {
        VStack(spacing: 0) {
            Header(mode: $mode, sheet: $sheet)
            ShortcutRow { sheet = .shortcuts }
                .padding(.vertical, 18)
            Panel { content }
                .disabled(sheet != nil)
                .overlay(alignment: .top) { NoticeBanner() }
                .padding(.horizontal, 20)
                .padding(.bottom, 10)
        }
        .background(Theme.background.ignoresSafeArea())
        .sheet(item: $sheet) { sheet in
            Group {
                switch sheet {
                case .settings: SettingsScreen()
                case .info: InfoScreen()
                case .voice: VoiceScreen()
                case .shortcuts: ShortcutEditor()
                case .tvs: NavigationStack { TVPicker { self.sheet = nil } }
                }
            }
            .fontDesign(.rounded)
            .tint(Theme.lavender)
        }
        .fontDesign(.rounded)
        .tint(Theme.lavender)
        // The remote has to fit on one screen without scrolling.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .onChange(of: remote.status) { _, status in
            // The viewer may have to look for the TV's remote before they can accept.
            var isPairing = false
            if case .awaitingApproval = status { isPairing = true }
            ScreenSleep.prevent(isPairing, for: "pairing")
        }
    }

    @ViewBuilder private var content: some View {
        switch remote.status {
        case .connecting where remote.tv?.clientKey != nil, .connected:
            switch mode {
            case .airMouse: AirMousePanel()
            case .keys: KeysPanel()
            case .keyboard: KeyboardPanel()
            case .apps: AppsPanel()
            }
        default:
            StatusPanel { sheet = .tvs }
        }
    }
}

/// Says what didn't work, and that the app is still connecting if that takes a while.
private struct NoticeBanner: View {
    @Environment(Remote.self) private var remote
    @State private var isSlow = false

    var body: some View {
        ZStack {
            if let notice = remote.notice {
                bubble { Text(notice) }
                    .onTapGesture { remote.notice = nil }
                    .task(id: notice) {
                        AccessibilityNotification.Announcement(notice).post()
                        if (try? await Task.sleep(for: .seconds(4))) != nil { remote.notice = nil }
                    }
            } else if isSlow, remote.status == .connecting, let tv = remote.tv, tv.clientKey != nil {
                bubble {
                    ProgressView()
                    Text("Connecting to \(tv.name)…")
                }
            }
        }
        .animation(.easeOut(duration: 0.2), value: remote.notice)
        .task(id: remote.status) {
            isSlow = false
            if (try? await Task.sleep(for: .seconds(1.2))) != nil { isSlow = true }
        }
    }

    private func bubble(@ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: 10, content: content)
            .font(.footnote.weight(.medium))
            .foregroundStyle(Theme.ink)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.key).shadow(radius: 8, y: 3)
            }
            .padding(12)
            .transition(.opacity)
    }
}
