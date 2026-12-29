import SwiftUI

/// The user's favourite apps, inputs, keys and headphones, one tap away.
struct ShortcutRow: View {
    @Environment(Remote.self) private var remote
    private let preferences = Preferences()
    let edit: () -> Void

    init(edit: @escaping () -> Void) { self.edit = edit }

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            ForEach(preferences.shortcuts.items) { shortcut in
                Button {
                    Haptics.tap()
                    remote.run(shortcut)
                } label: {
                    label(for: shortcut)
                        .foregroundStyle(remote.isOn(shortcut) ? Theme.rose : Theme.ink)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .contentShape(.rect)
                }
                .accessibilityLabel(shortcut.title)
                .accessibilityAddTraits(remote.isOn(shortcut) ? .isSelected : [])
            }
            if preferences.shortcuts.items.isEmpty {
                Text("Add shortcuts with the pencil.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.faintInk)
                    .frame(maxWidth: .infinity, minHeight: 56)
            }
            Button(action: edit) {
                Image(systemName: "pencil.line")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color(hex: 0x5D5AE7))
                    .frame(width: 26, height: 26)
                    .background(Color(hex: 0xDEDDFC), in: .circle)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .offset(x: 8, y: -20)
            .accessibilityLabel("Edit Shortcuts")
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 20)
    }

    @ViewBuilder private func label(for shortcut: Shortcut) -> some View {
        if let symbol = shortcut.symbol {
            Image(systemName: symbol).font(.system(size: 25, weight: .medium))
        } else {
            Text(shortcut.title)
                .font(.subheadline.weight(.semibold))
                // A single word would be hyphenated instead of shrunk.
                .lineLimit(shortcut.title.contains(" ") ? 2 : 1)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 3)
        }
    }
}

/// Lets the user choose and order the shortcuts.
struct ShortcutEditor: View {
    @Environment(Remote.self) private var remote
    @Environment(\.dismiss) private var dismiss
    private let preferences = Preferences()

    private var items: [Shortcut] { preferences.shortcuts.items }
    private var isFull: Bool { items.count >= Shortcut.limit }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(items) { row(for: $0) }
                        .onMove { preferences.shortcuts.items.move(fromOffsets: $0, toOffset: $1) }
                        .onDelete { preferences.shortcuts.items.remove(atOffsets: $0) }
                } header: {
                    Text("Shown")
                } footer: {
                    Text(isFull
                        ? "All \(Shortcut.limit) places are taken. Remove a shortcut to add another one."
                        : "Up to \(Shortcut.limit). Drag to reorder.")
                }
                if remote.state.bluetoothDevices.isEmpty {
                    Section("Bluetooth") {
                        Text("""
                            Headphones and speakers that are paired with the TV appear here while it is on. If yours \
                            don't, remove the TV in Settings and add it again. This renews the permission.
                            """)
                            .font(.footnote)
                            .foregroundStyle(Theme.faintInk)
                    }
                } else {
                    choices("Bluetooth", remote.state.bluetoothDevices.map(Shortcut.init))
                }
                choices("Keys", Shortcut.builtIn)
                choices("Apps", remote.state.apps.map(Shortcut.init))
                choices("Inputs", remote.state.inputs.map(Shortcut.init))
            }
            .environment(\.editMode, .constant(.active))
            .themedList()
            .navigationTitle("Shortcuts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Reset") { withAnimation { preferences.shortcuts.items = Shortcut.defaults } }
                }
            }
        }
    }

    @ViewBuilder private func choices(_ title: String, _ all: [Shortcut]) -> some View {
        let available = all.filter { choice in !items.contains { $0.id == choice.id } }
        if !available.isEmpty {
            Section(title) {
                ForEach(available) { shortcut in
                    Button {
                        withAnimation { preferences.shortcuts.items.append(shortcut) }
                    } label: {
                        HStack {
                            row(for: shortcut)
                            Spacer()
                            Image(systemName: "plus.circle.fill")
                                .foregroundStyle(isFull ? Theme.outline : Theme.lavender)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .disabled(isFull)
                    .accessibilityLabel("Add \(shortcut.title)")
                }
            }
        }
    }

    private func row(for shortcut: Shortcut) -> some View {
        Label(shortcut.title, systemImage: shortcut.symbol ?? "app")
            .foregroundStyle(Theme.ink)
    }
}
