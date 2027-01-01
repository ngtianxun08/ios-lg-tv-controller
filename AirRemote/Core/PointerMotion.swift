import Foundation

/// Turns finger movement on the pad into pointer movement on the TV.
enum PadMotion {
    /// Slow movement stays precise, fast swipes cross the whole screen.
    /// Distances are in points, `duration` in seconds.
    static func pointerDelta(dx: Double, dy: Double, duration: Double, speed: Double) -> (dx: Double, dy: Double) {
        let pointsPerSecond = hypot(dx, dy) / max(duration, 1 / 240)
        let gain = (1.6 + 3.4 * smoothstep(pointsPerSecond, from: 60, to: 1400)) * speed
        return (dx * gain, dy * gain)
    }

    private static func smoothstep(_ value: Double, from low: Double, to high: Double) -> Double {
        let t = min(max((value - low) / (high - low), 0), 1)
        return t * t * (3 - 2 * t)
    }
}

/// Turns finger movement into arrow keys, one for every swipe.
struct Swipe {
    /// How far a finger has to slide, in points.
    static let distance = 30.0

    private var travel = (dx: 0.0, dy: 0.0)
    private var latest: RemoteKey?

    /// Returns a key as soon as the direction is clear, and another one only when the finger turns.
    mutating func key(afterMoving dx: Double, _ dy: Double) -> RemoteKey? {
        travel.dx += dx
        travel.dy += dy
        let isVertical = abs(travel.dy) > abs(travel.dx)
        let (along, across) = isVertical ? (travel.dy, travel.dx) : (travel.dx, travel.dy)
        guard abs(along) >= Self.distance else { return nil }
        travel = (0, 0)
        let key: RemoteKey = isVertical ? (along < 0 ? .up : .down) : (along < 0 ? .left : .right)
        // Thumbs swipe in a curve, which doesn't count as a turn.
        guard latest == nil || (key != latest && abs(along) > 2 * abs(across)) else { return nil }
        latest = key
        return key
    }
}

struct Vector3: Hashable, Sendable {
    var x: Double, y: Double, z: Double

    func dot(_ other: Vector3) -> Double { x * other.x + y * other.y + z * other.z }
}

/// Turns the phone's rotation into pointer movement, like LG's Magic Remote.
///
/// Turning is measured around the direction of gravity, not around the phone's
/// own axes. That way pointing left moves the pointer left whether the phone
/// lies flat in the hand or is held upright.
struct AirMotion {
    /// Hand tremor and sensor noise below this rate (radians per second) are ignored.
    static let deadZone = 0.012

    private var smoothed = (yaw: 0.0, pitch: 0.0)

    /// - Parameters:
    ///   - rotation: Rotation rate around the phone's axes, in radians per second.
    ///   - gravity: Gravity in the phone's axes, in g.
    ///   - duration: Seconds since the previous sample.
    mutating func pointerDelta(
        rotation: Vector3, gravity: Vector3, duration: Double, speed: Double
    ) -> (dx: Double, dy: Double) {
        let length = max(sqrt(gravity.dot(gravity)), 0.001)
        let up = Vector3(x: -gravity.x / length, y: -gravity.y / length, z: -gravity.z / length)
        let yaw = rotation.dot(up)

        // The phone's x axis, levelled, points to the user's right. It vanishes
        // when the phone is held on its side; fall back to the plain x axis then.
        let level = Vector3(x: 1 - up.x * up.x, y: -up.x * up.y, z: -up.x * up.z)
        let levelLength = sqrt(level.dot(level))
        let pitch = levelLength > 0.3 ? rotation.dot(level) / levelLength : rotation.x

        // A short low-pass filter takes the shake out without a lag you can feel.
        let blend = duration / (duration + 0.012)
        smoothed.yaw += (yaw - smoothed.yaw) * blend
        smoothed.pitch += (pitch - smoothed.pitch) * blend

        let rate = hypot(smoothed.yaw, smoothed.pitch)
        guard rate > Self.deadZone else { return (0, 0) }
        let pixelsPerRadian = 3400 * (0.4 + 1.1 * (1 - exp(-rate / 0.8))) * speed
        // Turning left is positive yaw and tilting up is positive pitch, while
        // the TV counts pixels to the right and down.
        return (-smoothed.yaw * duration * pixelsPerRadian, -smoothed.pitch * duration * pixelsPerRadian)
    }

    mutating func reset() { smoothed = (0, 0) }
}
