import SwiftUI

/// Types into the text field that is open on the TV.
struct KeyboardPanel: View {
    @Environment(Remote.self) private var remote
    @State private var text = ""
    @FocusState private var isTyping: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            TextField("Type here", text: $text)
                .font(.title3)
                .foregroundStyle(Theme.ink)
                .focused($isTyping)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .onSubmit(submit)
                .padding(.horizontal, 16)
                .frame(minHeight: 54)
                .background(Theme.key, in: .rect(cornerRadius: 16))
                .overlay {
                    if remote.state.isTextFieldFocused {
                        RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.lavender, lineWidth: 1.5)
                    }
                }

            Label(
                remote.state.isTextFieldFocused ? "Typing on the TV" : "Select a text field on the TV, then type here.",
                systemImage: remote.state.isTextFieldFocused ? "checkmark.circle.fill" : "character.cursor.ibeam"
            )
            .font(.footnote)
            .foregroundStyle(Theme.faintInk)

            HStack(spacing: 12) {
                button("delete.left", "Delete") {
                    if text.isEmpty { remote.deleteBackward() } else { text.removeLast() }
                }
                button("xmark", "Clear") { text = "" }
                button("return", "Enter", action: submit)
            }

            Spacer(minLength: 0)
        }
        .padding(18)
        .contentShape(.rect)
        .onTapGesture { isTyping = false }
        .onAppear { isTyping = true }
        .onChange(of: text) { _, text in remote.type(text) }
        // A new text field on the TV starts empty here, too.
        .onChange(of: remote.state.isTextFieldFocused) { text = "" }
    }

    private func submit() {
        remote.submitText()
        text = ""
        isTyping = true
    }

    private func button(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Label(title, systemImage: symbol)
                .labelStyle(.iconOnly)
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(Theme.lavender)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(Theme.key, in: .rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}
