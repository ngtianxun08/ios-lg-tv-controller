import SwiftUI

/// Reports fingers the way a touchpad does. SwiftUI's gestures can't tell one finger from two.
struct TouchSurface: UIViewRepresentable {
    let onEvent: (TouchSurfaceView.Event) -> Void

    func makeUIView(context: Context) -> TouchSurfaceView { TouchSurfaceView() }
    func updateUIView(_ view: TouchSurfaceView, context: Context) { view.onEvent = onEvent }
}

final class TouchSurfaceView: UIView {
    /// What the fingers do, with pauses and durations in seconds.
    enum Event {
        /// A finger touches the surface, a while after the last one left it.
        case touch(afterPause: Double)
        /// A single finger moves. The duration is the time since it moved last.
        case move(dx: Double, dy: Double, duration: Double)
        /// That finger leaves, a while after it moved last.
        case lift(afterPause: Double)
        /// A short touch that stays in its place.
        case tap(fingers: Int)
        case scroll(dx: Double, dy: Double)
    }

    /// Touches that start this close to the right edge scroll.
    static let railWidth = 40.0
    private static let scrollStep = 12.0

    var onEvent: (Event) -> Void = { _ in }

    /// In the order they touched the screen. Movement follows the first.
    private var fingers: [UITouch] = []
    /// The most fingers at once since the first one touched the surface.
    private var mostFingers = 0
    private var began = 0.0
    private var latest = 0.0
    private var ended = 0.0
    private var travel = CGVector.zero
    private var hasMoved = false
    private var isScrolling = false
    private let glow = CAGradientLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        clipsToBounds = true
        glow.type = .radial
        glow.colors = [UIColor(Theme.lavender).withAlphaComponent(0.35).cgColor, UIColor.clear.cgColor]
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.endPoint = CGPoint(x: 1, y: 1)
        glow.bounds.size = CGSize(width: 130, height: 130)
        glow.opacity = 0
        layer.addSublayer(glow)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used") }

    // Otherwise iOS answers a tap with three fingers, too, with its bar for undoing and copying.
    override var editingInteractionConfiguration: UIEditingInteractionConfiguration { .none }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if fingers.isEmpty, let touch = touches.first {
            began = touch.timestamp
            latest = began
            mostFingers = 0
            isScrolling = touch.location(in: self).x > bounds.width - Self.railWidth
            onEvent(.touch(afterPause: began - ended))
        }
        fingers += touches
        mostFingers = max(mostFingers, fingers.count)
        if fingers.count > 1 { isScrolling = true }
        // The first of several fingers often slips a little before the others arrive.
        travel = .zero
        hasMoved = false
        showGlow()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let finger = fingers.first, touches.contains(finger) else { return }
        let from = finger.precisePreviousLocation(in: self), to = finger.preciseLocation(in: self)
        let duration = finger.timestamp - latest
        latest = finger.timestamp
        travel.dx += to.x - from.x
        travel.dy += to.y - from.y
        showGlow()

        // A tap is never perfectly still. Only take movement seriously once it is deliberate.
        if !hasMoved {
            guard hypot(travel.dx, travel.dy) > (fingers.count > 1 ? Self.scrollStep : 5) else { return }
            hasMoved = true
            // A swipe to the left often starts on the rail.
            if mostFingers == 1, abs(travel.dx) > abs(travel.dy) { isScrolling = false }
            if !isScrolling { travel = .zero }
        }
        if isScrolling {
            scroll()
        } else {
            onEvent(.move(dx: to.x - from.x, dy: to.y - from.y, duration: duration))
        }
    }

    /// Sends a step for every bit of travel, like the notches of a mouse wheel.
    private func scroll() {
        let isVertical = abs(travel.dy) >= abs(travel.dx)
        let distance = isVertical ? travel.dy : travel.dx
        guard abs(distance) >= Self.scrollStep else { return }
        travel = .zero
        onEvent(isVertical ? .scroll(dx: 0, dy: distance) : .scroll(dx: distance, dy: 0))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        lift(touches)
        guard fingers.isEmpty else { return }
        if !hasMoved {
            // Several fingers don't touch and leave at quite the same time. A single one on the rail only scrolls.
            let isTap = mostFingers > 1 ? ended - began < 0.4 : ended - began < 0.3 && !isScrolling
            if isTap { onEvent(.tap(fingers: mostFingers)) }
        } else if !isScrolling {
            onEvent(.lift(afterPause: ended - latest))
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        lift(touches)
    }

    private func lift(_ touches: Set<UITouch>) {
        fingers.removeAll(where: touches.contains)
        if let touch = touches.first { ended = touch.timestamp }
        if fingers.isEmpty { glow.opacity = 0 }
    }

    private func showGlow() {
        guard let finger = fingers.first else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glow.position = finger.location(in: self)
        glow.opacity = 1
        CATransaction.commit()
    }
}
