import SwiftUI

/// The buttons of a regular remote.
struct KeysPanel: View {
    enum Page: String { case directions, numbers }

    @AppStorage("keysPage") private var page = Page.directions

    var body: some View {
        VStack(spacing: 14) {
            SegmentedToggle(selection: $page, choices: [(.directions, "D-Pad"), (.numbers, "Numbers")])
            switch page {
            case .directions: DirectionKeys()
            case .numbers: NumberKeys()
            }
        }
        .padding(18)
    }
}

private struct DirectionKeys: View {
    @Environment(Remote.self) private var remote

    var body: some View {
        VStack(spacing: 12) {
            DPad()
                .aspectRatio(1, contentMode: .fit)
                .frame(maxWidth: 270, maxHeight: .infinity)
                .padding(.vertical, 4)
            HStack(spacing: 12) {
                Key(.back)
                Key(.home)
                Key(.quickSettings)
            }
            HStack(spacing: 12) {
                Rocker(down: .volumeDown, up: .volumeUp, title: volume)
                Rocker(down: .channelDown, up: .channelUp, title: "CH")
            }
            HStack(spacing: 12) {
                Key(.mute)
                Key(.rewind)
                Key(.play)
                Key(.pause)
                Key(.fastForward)
            }
        }
    }

    private var volume: String {
        if remote.state.isMuted { return "Muted" }
        return remote.state.volume.map { "Vol \($0)" } ?? "Vol"
    }
}

private struct NumberKeys: View {
    private let rows: [[RemoteKey]] = [
        [.one, .two, .three], [.four, .five, .six], [.seven, .eight, .nine], [.dash, .zero, .channelList],
        [.info, .guide, .exit],
    ]

    var body: some View {
        VStack(spacing: 12) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 12) {
                    ForEach(row, id: \.self) { Key($0, maxHeight: 76) }
                }
            }
            HStack(spacing: 12) {
                colored(.red, 0xD8504D)
                colored(.green, 0x4FA66A)
                colored(.yellow, 0xD9B44A)
                colored(.blue, 0x4F7BD8)
            }
            Spacer(minLength: 0)
        }
    }

    private func colored(_ key: RemoteKey, _ color: UInt32) -> some View {
        KeyButton(key) { isPressed in
            Capsule()
                .fill(Color(hex: color))
                .frame(height: 14)
                .frame(maxWidth: .infinity, minHeight: 44)
                .opacity(isPressed ? 0.5 : 1)
        }
    }
}

/// A plain key with a symbol or, for digits, its number.
private struct Key: View {
    private let key: RemoteKey
    private let maxHeight: CGFloat

    init(_ key: RemoteKey, maxHeight: CGFloat = 52) {
        self.key = key
        self.maxHeight = maxHeight
    }

    var body: some View {
        KeyButton(key) { isPressed in
            Group {
                if let symbol = key.symbol {
                    Image(systemName: symbol).font(.system(size: 19, weight: .medium)).foregroundStyle(Theme.lavender)
                } else {
                    Text(key.title).font(.title2.weight(.semibold)).foregroundStyle(Theme.ink)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, maxHeight: maxHeight)
            .background(isPressed ? Theme.outline : Theme.key, in: .rect(cornerRadius: 16))
        }
    }
}

/// Two keys that belong together, with a caption between them.
private struct Rocker: View {
    let down: RemoteKey
    let up: RemoteKey
    let title: String

    var body: some View {
        HStack(spacing: 0) {
            side(down)
            Text(title)
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.faintInk)
                .lineLimit(1)
                .fixedSize()
                .accessibilityHidden(true)
            side(up)
        }
        .background(Theme.key, in: .rect(cornerRadius: 16))
    }

    private func side(_ key: RemoteKey) -> some View {
        KeyButton(key) { isPressed in
            Image(systemName: symbol(for: key))
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Theme.lavender)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background { if isPressed { RoundedRectangle(cornerRadius: 16).fill(Theme.outline) } }
        }
    }

    private func symbol(for key: RemoteKey) -> String {
        switch key {
        case .volumeUp: "plus"
        case .volumeDown: "minus"
        case .channelUp: "chevron.up"
        default: "chevron.down"
        }
    }
}

/// The ring of arrows around OK.
private struct DPad: View {
    var body: some View {
        GeometryReader { area in
            let size = min(area.size.width, area.size.height)
            ZStack {
                Circle().fill(Theme.key)
                ForEach(Arrow.allCases, id: \.self) { arrow in
                    KeyButton(arrow.key, shape: Wedge(angle: arrow.angle)) { isPressed in
                        ZStack {
                            if isPressed { Wedge(angle: arrow.angle).fill(Theme.outline) }
                            Image(systemName: arrow.key.symbol ?? "")
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundStyle(Theme.lavender)
                                .offset(x: arrow.x * size * 0.36, y: arrow.y * size * 0.36)
                        }
                        .frame(width: size, height: size)
                    }
                }
                KeyButton(.ok, shape: Circle()) { isPressed in
                    Text("OK")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: size * 0.42, height: size * 0.42)
                        .background(Theme.raisedIndigo, in: .circle)
                        .opacity(isPressed ? 0.7 : 1)
                }
            }
            .frame(width: size, height: size)
            .position(x: area.size.width / 2, y: area.size.height / 2)
        }
    }

    private enum Arrow: CaseIterable {
        case up, left, right, down

        var key: RemoteKey {
            switch self {
            case .up: .up
            case .left: .left
            case .right: .right
            case .down: .down
            }
        }

        var x: CGFloat { self == .left ? -1 : self == .right ? 1 : 0 }
        var y: CGFloat { self == .up ? -1 : self == .down ? 1 : 0 }
        var angle: Angle { .radians(atan2(y, x)) }
    }

    /// A quarter of the ring.
    private struct Wedge: Shape {
        let angle: Angle

        func path(in rect: CGRect) -> Path {
            Path { path in
                let center = CGPoint(x: rect.midX, y: rect.midY)
                path.move(to: center)
                path.addArc(
                    center: center, radius: min(rect.width, rect.height) / 2,
                    startAngle: angle - .degrees(45), endAngle: angle + .degrees(45), clockwise: false)
                path.closeSubpath()
            }
        }
    }
}
