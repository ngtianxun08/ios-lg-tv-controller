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
                        let isSelected = tv.id == remote.tv?.id
                        Button {
                            if !isSelected { remote.select(tv) }
                            dismiss()
                        } label: {
                            TVRow(name: tv.name, detail: isSelected ? remote.status.title : tv.host, isSelected: isSelected)
                                .contextMenu {
                                    Button("Remove", systemImage: "trash", role: .destructive) { remote.forget(tv) }
                                }
                        }
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                        .swipeActions {
                            // Without this, it would have the app's colour instead of the usual red.
                            Button("Remove", role: .destructive) { remote.forget(tv) }.tint(.red)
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

    private func speed(_ title: String, _ value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            // The slider says it, too.
            Text(title).accessibilityHidden(true)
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
