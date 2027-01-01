import SwiftUI

/// The look of the remote: near-black surfaces, lavender icons and raised indigo buttons.
enum Theme {
    static let background = Color(hex: 0x1B1A20)
    static let panel = Color(hex: 0x141318)
    static let key = Color(hex: 0x24232C)
    static let ink = Color(hex: 0xE8E9FD)
    static let faintInk = Color(hex: 0xA09FB5)
    static let lavender = Color(hex: 0xA5A6FD)
    static let rose = Color(hex: 0xB56E6D)
    static let outline = Color(hex: 0x3D3B45)
    static let indigo = LinearGradient(
        colors: [Color(hex: 0x6E6FA8), Color(hex: 0x3C3D75)], startPoint: .topLeading, endPoint: .bottomTrailing)

    /// Indigo that catches the light at its upper edge.
    static let raisedIndigo: some ShapeStyle = indigo.shadow(.inner(color: .white.opacity(0.25), radius: 4, x: 1, y: 3))
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// An important button, such as ACTIONS.
struct RaisedButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 18)
            .frame(minHeight: 44)
            .background(Theme.raisedIndigo, in: .capsule)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(.capsule)
    }
}

/// A less important button next to a raised one.
struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.lavender)
            .padding(.horizontal, 18)
            .frame(minHeight: 44)
            .overlay { Capsule().strokeBorder(Theme.outline, lineWidth: 1) }
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(.capsule)
    }
}

/// The framed area below the shortcuts.
struct Panel<Content: View>: View {
    @ViewBuilder var content: Content

    private let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.panel, in: shape)
            .overlay {
                shape.strokeBorder(
                    LinearGradient(colors: [.black, Color(hex: 0x3B3B45)], startPoint: .top, endPoint: .bottom),
                    lineWidth: 1.5)
                shape.strokeBorder(
                    LinearGradient(
                        stops: [.init(color: .clear, location: 0.6), .init(color: Color(hex: 0x7B76DA), location: 1)],
                        startPoint: .leading, endPoint: .trailing),
                    lineWidth: 1.5)
            }
    }
}

/// Choices side by side, with the selected one filled in.
struct SegmentedToggle<Choice: Hashable>: View {
    @Binding var selection: Choice
    let choices: [(value: Choice, title: String)]
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 0) {
            ForEach(choices, id: \.value) { choice in
                let isSelected = choice.value == selection
                Button {
                    Haptics.tap()
                    withAnimation(.snappy(duration: 0.25)) { selection = choice.value }
                } label: {
                    Text(choice.title)
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .padding(.horizontal, 6)
                        .foregroundStyle(isSelected ? .white : Theme.faintInk)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background {
                            if isSelected {
                                Capsule().fill(Theme.rose).matchedGeometryEffect(id: "selection", in: namespace)
                            }
                        }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .overlay { Capsule().strokeBorder(Theme.outline, lineWidth: 1) }
    }
}
