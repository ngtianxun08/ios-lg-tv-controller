import SwiftUI

/// Lists the TVs on this network. Shown inside a navigation stack.
struct TVPicker: View {
    @Environment(Remote.self) private var remote
    @State private var finder = TVFinder(connector: .network)
    @State private var address = ""
    @State private var isSlow = false
    /// Called once a TV was chosen.
    let done: () -> Void

    var body: some View {
        List {
            Section {
                ForEach(finder.tvs) { tv in
                    Button {
                        remote.select(tv)
                        done()
                    } label: {
                        TVRow(name: tv.name, detail: tv.host, isSelected: tv.id == remote.tv?.id)
                    }
                    .accessibilityAddTraits(tv.id == remote.tv?.id ? .isSelected : [])
                }
                status
            } footer: {
                if isSlow, finder.tvs.isEmpty, finder.problem == nil {
                    Text("""
                        Is the TV on, and on the same Wi-Fi as your iPhone? Guest networks often keep devices apart. \
                        On the TV, also turn on LG Connect Apps or Mobile TV On in the network settings.
                        """)
                }
            }

            Section {
                HStack {
                    TextField("192.168.1.20", text: $address)
                        .keyboardType(.decimalPad)
                        .accessibilityLabel("IP Address")
                    Button("Connect") {
                        remote.select(host: address)
                        done()
                    }
                    // Otherwise the whole row is the button.
                    .buttonStyle(.borderless)
                    .disabled(IPv4(address) == nil)
                }
            } header: {
                Text("Or enter its IP address")
            } footer: {
                Text("You find it on the TV under Settings, Network, your connection.")
            }
        }
        .themedList()
        .navigationTitle("Choose a TV")
        .navigationBarTitleDisplayMode(.inline)
        // The decimal pad types a comma in many regions.
        .onChange(of: address) { address = address.replacingOccurrences(of: ",", with: ".") }
        .task { await finder.search() }
        .task {
            try? await Task.sleep(for: .seconds(8))
            isSlow = true
        }
    }

    @ViewBuilder private var status: some View {
        switch finder.problem {
        case .noWiFi:
            Label("Connect your iPhone to the Wi-Fi your TV uses.", systemImage: "wifi.slash")
        case .permissionDenied:
            Label("Allow Air Remote to use the local network.", systemImage: "network.slash")
            Link("Open Settings", destination: URL(string: UIApplication.openSettingsURLString)!)
        case nil:
            HStack(spacing: 14) {
                ProgressView()
                Text(finder.tvs.isEmpty ? "Looking for TVs…" : "Looking for more…").foregroundStyle(Theme.faintInk)
            }
        }
    }
}

/// A TV in a list.
struct TVRow: View {
    let name: String
    let detail: String
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "tv").foregroundStyle(Theme.lavender).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).foregroundStyle(Theme.ink)
                Text(detail).font(.footnote).foregroundStyle(Theme.faintInk)
            }
            Spacer()
            if isSelected {
                Image(systemName: "checkmark").foregroundStyle(Theme.lavender).accessibilityHidden(true)
            }
        }
        .contentShape(.rect)
    }
}

extension View {
    /// The remote's colors for lists and forms.
    func themedList() -> some View {
        scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .environment(\.defaultMinListRowHeight, 48)
    }
}
