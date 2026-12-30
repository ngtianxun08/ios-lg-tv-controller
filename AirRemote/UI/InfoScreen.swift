import SwiftUI

/// What the TV is doing, and what to try when something doesn't work.
struct InfoScreen: View {
    @Environment(Remote.self) private var remote
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let tv = remote.tv {
                    Section("TV") {
                        LabeledContent("Name", value: tv.name)
                        LabeledContent("Status", value: remote.status.title)
                        if remote.status == .connected {
                            if let showing { LabeledContent("Showing", value: showing) }
                            if let volume = remote.state.volume {
                                LabeledContent("Volume", value: remote.state.isMuted ? "\(volume), muted" : "\(volume)")
                            }
                        }
                        LabeledContent("IP address", value: tv.host)
                    }
                }
                Section("Help") {
                    help("The TV doesn't show up", """
                        Your iPhone and the TV must be on the same network. Guest Wi-Fi often keeps devices apart, and \
                        a VPN on the iPhone can get in the way.

                        On the TV, turn on LG Connect Apps or Mobile TV On in the network settings.
                        """)
                    help("The TV doesn't turn on", """
                        On the TV, turn on Turn on via Wi-Fi. Depending on the model it is under General, Devices, TV \
                        Management or under Support, IP Control Settings, Wake on LAN.

                        iPhone apps can only wake a TV that stays reachable in standby. Quick Start+ or Always Ready \
                        helps. A TV that was unplugged needs its own remote.
                        """)
                    help("Typing doesn't work", """
                        First select a text field on the TV so its own keyboard appears. Some apps, such as Netflix, \
                        use a keyboard of their own that can only be operated with the arrows or the pointer.
                        """)
                    help("Buttons do nothing", """
                        Remove the TV in Settings, add it again and choose Accept on the TV. This renews the permission.
                        """)
                }
                Section {
                    LabeledContent("Version", value: version)
                } footer: {
                    Text("Air Remote is not made by or affiliated with LG Electronics.")
                }
            }
            .themedList()
            .navigationTitle("Information")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private var showing: String? {
        guard let id = remote.state.foregroundAppID else { return nil }
        return remote.state.inputs.first { $0.appID == id }?.title ?? remote.state.apps.first { $0.id == id }?.title
    }

    private var version: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] ?? "") (\(info?["CFBundleVersion"] ?? ""))"
    }

    private func help(_ title: String, _ text: String) -> some View {
        DisclosureGroup(title) {
            Text(text).font(.subheadline).foregroundStyle(Theme.faintInk)
        }
    }
}
