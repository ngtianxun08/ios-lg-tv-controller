import SwiftUI

/// Reports fingers the way a touchpad does. SwiftUI's gestures can't tell one finger from two.
struct TouchSurface: UIViewRepresentable {
    let onEvent: (TouchSurfaceView.Event) -> Void

    func makeUIView(context: Context) -> TouchSurfaceView { TouchSurfaceView() }
    func updateUIView(_ view: TouchSurfaceView, context: Context) { view.onEvent = onEvent }
}

final class TouchSurfaceView: UIView {
    enum Event {
        case move(dx: Double, dy: Double, duration: Double)
        case scroll(dx: Double, dy: Double)
        case click
    }

    /// Touches that start this close to the right edge scroll.
    static let railWidth = 40.0

    var onEvent: (Event) -> Void = { _ in }

    /// In the order they touched the screen. Movement follows the first.
    private var fingers: [UITouch] = []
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

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if fingers.isEmpty, let touch = touches.first {
            began = touch.timestamp
            latest = began
            travel = .zero
            hasMoved = false
            isScrolling = touch.location(in: self).x > bounds.width - Self.railWidth
        }
        fingers += touches
        if fingers.count > 1, !isScrolling {
            isScrolling = true
            travel = .zero
        }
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
            guard hypot(travel.dx, travel.dy) > 5 else { return }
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
        let step = 12.0
        let isVertical = abs(travel.dy) >= abs(travel.dx)
        let distance = isVertical ? travel.dy : travel.dx
        guard abs(distance) >= step else { return }
        travel = .zero
        onEvent(isVertical ? .scroll(dx: 0, dy: distance) : .scroll(dx: distance, dy: 0))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        let isTap = !hasMoved && !isScrolling && fingers.count == 1 && (touches.first?.timestamp ?? .infinity) - began < 0.3
        if isTap { onEvent(.click) }
        lift(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        lift(touches)
    }

    private func lift(_ touches: Set<UITouch>) {
        fingers.removeAll(where: touches.contains)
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
