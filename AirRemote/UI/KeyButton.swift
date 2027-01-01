import SwiftUI

/// A key of the remote. It reacts as soon as it is touched, and keys such as
/// volume repeat while they are held.
struct KeyButton<Label: View>: View {
    @Environment(Remote.self) private var remote
    // Unlike plain state, this is reset even when the system takes the touch away.
    // Otherwise the volume could keep rising after a phone call interrupts.
    @GestureState private var isPressed = false
    @State private var hasSent = false

    private let key: RemoteKey
    private let shape: AnyShape
    private let label: (_ isPressed: Bool) -> Label

    init(
        _ key: RemoteKey, shape: some Shape = Rectangle(), @ViewBuilder label: @escaping (_ isPressed: Bool) -> Label
    ) {
        self.key = key
        self.shape = AnyShape(shape)
        self.label = label
    }

    var body: some View {
        label(isPressed)
            .contentShape([.interaction, .accessibility], shape)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($isPressed) { _, state, _ in state = true }
                    .onChanged { _ in
                        if !hasSent { press() }
                        hasSent = true
                    }
                    .onEnded { _ in hasSent = false }
            )
            .task(id: isPressed) {
                guard isPressed else { return hasSent = false }
                if key.repeats { await repeatWhileHeld { press() } }
            }
            .accessibilityElement()
            .accessibilityLabel(key.title)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { press() }
    }

    private func press() {
        Haptics.tap()
        remote.press(key)
    }
}

/// Repeats a key that was pressed until the task is cancelled.
@MainActor
func repeatWhileHeld(_ press: @MainActor () -> Void) async {
    guard (try? await Task.sleep(for: .milliseconds(450))) != nil else { return }
    repeat { press() } while (try? await Task.sleep(for: .milliseconds(120))) != nil
}
