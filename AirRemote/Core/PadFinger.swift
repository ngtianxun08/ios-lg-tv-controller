import Foundation

/// What one finger does on the pad: a slide moves the pointer, a quick swipe presses an arrow key.
///
/// The TV hides its pointer when an arrow key is pressed. As soon as the pointer moves again, the TV selects what is
/// below it. So while it is hidden, movement waits until it is clear that it isn't a swipe. A pointer in use follows
/// the finger at once, and goes back if that was a swipe after all.
struct PadFinger {
    /// How far a swipe goes at least, in points.
    private static let swipeLength = 30.0

    /// Whether the TV shows its pointer.
    private var isPointing = false
    /// Whether the last movement was a swipe.
    private var hasSwiped = false

    /// The finger's way since it touched the pad, in points, how many seconds it took, and its latest speed.
    private var way = (dx: 0.0, dy: 0.0)
    private var time = 0.0
    private var speed = 0.0
    /// How far the pointer has followed it, and how far it still has to.
    private var followed = (dx: 0.0, dy: 0.0)
    private var waiting = (dx: 0.0, dy: 0.0)

    /// - Parameter pause: Seconds since the last finger left the pad.
    mutating func touch(afterPause pause: Double) {
        // The TV also hides a pointer that hasn't moved for a while.
        if pause > 5 { isPointing = false }
        way = (0, 0)
        time = 0
        speed = 0
        followed = (0, 0)
        waiting = (0, 0)
    }

    /// - Parameters:
    ///   - duration: Seconds since the finger moved last.
    ///   - pointerSpeed: The speed chosen in Settings.
    mutating func move(dx: Double, dy: Double, duration: Double, pointerSpeed: Double) -> PointerEvent? {
        advance(dx: dx, dy: dy, duration: duration)
        let delta = PadMotion.pointerDelta(dx: dx, dy: dy, duration: duration, speed: pointerSpeed)
        waiting.dx += delta.dx
        waiting.dy += delta.dy
        return isPointing || !isQuick ? follow() : nil
    }

    /// - Parameter pause: Seconds since the finger moved last.
    mutating func lift(afterPause pause: Double) -> [PointerEvent] {
        advance(dx: 0, dy: 0, duration: pause)
        if let key = swipe {
            let wayBack: [PointerEvent] = isPointing ? [.move(dx: -followed.dx, dy: -followed.dy)] : []
            isPointing = false
            hasSwiped = true
            return wayBack + [.press(key)]
        }
        if !isPointing, isQuick, length < Self.swipeLength {
            // Too short to mean anything, unless it was a tap that slipped.
            return length < 12 ? [tap] : []
        }
        return follow().map { [$0] } ?? []
    }

    /// A tap is meant for what is below the pointer or, after a swipe, for what that selected.
    var tap: PointerEvent { hasSwiped ? .press(.ok) : .click }

    private mutating func advance(dx: Double, dy: Double, duration: Double) {
        way.dx += dx
        way.dy += dy
        time += duration
        speed += (hypot(dx, dy) / max(duration, 1 / 240) - speed) * duration / (duration + 0.03)
    }

    private mutating func follow() -> PointerEvent? {
        guard waiting.dx != 0 || waiting.dy != 0 else { return nil }
        let event = PointerEvent.move(dx: waiting.dx, dy: waiting.dy)
        followed.dx += waiting.dx
        followed.dy += waiting.dy
        waiting = (0, 0)
        isPointing = true
        hasSwiped = false
        return event
    }

    private var length: Double { hypot(way.dx, way.dy) }

    /// Whether this can be a swipe so far. While the pointer is in use, the finger has to be quicker for that, and it
    /// mustn't stop before it leaves.
    private var isQuick: Bool {
        if isPointing { return time < 0.25 && speed > 300 }
        return time < 0.2 || (time < 0.35 && length > 150 * time)
    }

    private var swipe: RemoteKey? {
        let along = max(abs(way.dx), abs(way.dy)), across = min(abs(way.dx), abs(way.dy))
        // Thumbs swipe in a curve, but there is no arrow key for a diagonal.
        guard isQuick, along >= Self.swipeLength, along > 1.2 * across else { return nil }
        if abs(way.dx) > abs(way.dy) { return way.dx < 0 ? .left : .right }
        return way.dy < 0 ? .up : .down
    }
}
