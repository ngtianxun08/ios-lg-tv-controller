import SwiftUI

/// Reports fingers the way a touchpad does. SwiftUI's gestures can't tell one finger from two.
struct TouchSurface: UIViewRepresentable {
    /// Whether a finger along the right edge scrolls.
    let hasRail: Bool
    let onEvent: (TouchSurfaceView.Event) -> Void

    func makeUIView(context: Context) -> TouchSurfaceView { TouchSurfaceView() }

    func updateUIView(_ view: TouchSurfaceView, context: Context) {
        view.hasRail = hasRail
        view.onEvent = onEvent
    }
}

final class TouchSurfaceView: UIView {
    enum Event {
        case move(dx: Double, dy: Double, duration: Double)
        case scroll(dx: Double, dy: Double)
        /// A short touch that stayed in its place.
        case tap(fingers: Int)
        /// The last finger left.
        case lift
    }

    /// Touches that start this close to the right edge scroll if there is a rail.
    static let railWidth = 40.0
    private static let scrollStep = 12.0

    var hasRail = false
    var onEvent: (Event) -> Void = { _ in }

    /// In the order they touched the screen. Movement follows the first.
    private var fingers: [UITouch] = []
    /// The most fingers at once since the first one touched the screen.
    private var mostFingers = 0
    private var began = 0.0
    private var latest = 0.0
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
            isScrolling = hasRail && touch.location(in: self).x > bounds.width - Self.railWidth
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
        let time = (touches.first?.timestamp ?? .infinity) - began
        // Several fingers don't touch and leave at quite the same time. A single one on the rail only scrolls.
        lift(touches, isTap: !hasMoved && (mostFingers > 1 ? time < 0.4 : time < 0.3 && !isScrolling))
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        lift(touches, isTap: false)
    }

    private func lift(_ touches: Set<UITouch>, isTap: Bool) {
        fingers.removeAll(where: touches.contains)
        guard fingers.isEmpty else { return }
        glow.opacity = 0
        if isTap { onEvent(.tap(fingers: mostFingers)) }
        onEvent(.lift)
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
