import SwiftUI

struct SettingsScreen: View {
    @Environment(Remote.self) private var remote
    @Environment(\.dismiss) private var dismiss
    private let preferences = Preferences()

    var body: some View {
        NavigationStack {
            List {
                Section("TV") {
                    ForEach(remote.savedTVs) { tv in
                        Button {
                            if tv.id != remote.tv?.id { remote.select(tv) }
                            dismiss()
                        } label: {
                            row(tv)
                        }
                        .swipeActions {
                            Button("Remove", role: .destructive) { remote.forget(tv) }
                        }
                    }
                    NavigationLink("Add a TV") { TVPicker { dismiss() } }
                }

                Section("Pointer") {
                    speed("Pad speed", preferences.$padSpeed)
                    speed("Movement speed", preferences.$motionSpeed)
                    Toggle("Hold to move", isOn: preferences.$holdsToMove)
                    Toggle("Reverse scrolling", isOn: preferences.$reversesScrolling)
                }

                Section {
                    Toggle("Vibrate on key press", isOn: preferences.$vibrates)
                } footer: {
                    Text("With Hold to move off, Movement follows your iPhone all the time and holding pauses it.")
                }
            }
            .themedList()
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private func row(_ tv: SavedTV) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "tv").foregroundStyle(Theme.lavender)
            VStack(alignment: .leading, spacing: 2) {
                Text(tv.name).foregroundStyle(Theme.ink)
                Text(tv.id == remote.tv?.id ? remote.status.title : tv.host)
                    .font(.footnote)
                    .foregroundStyle(Theme.faintInk)
            }
            Spacer()
            if tv.id == remote.tv?.id { Image(systemName: "checkmark").foregroundStyle(Theme.lavender) }
        }
        .contentShape(.rect)
        .contextMenu { Button("Remove", systemImage: "trash", role: .destructive) { remote.forget(tv) } }
    }

    private func speed(_ title: String, _ value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
            Slider(value: value, in: 0.4...2, step: 0.1) {
                Text(title)
            } minimumValueLabel: {
                Image(systemName: "tortoise").foregroundStyle(Theme.faintInk)
            } maximumValueLabel: {
                Image(systemName: "hare").foregroundStyle(Theme.faintInk)
            }
        }
    }
}
