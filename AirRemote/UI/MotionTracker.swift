import CoreMotion

/// Turns the way the phone is moved into pointer movement.
@MainActor
final class MotionTracker {
    // Creating one is expensive and an app should only have one.
    private static let manager = CMMotionManager()

    static var isAvailable: Bool { manager.isDeviceMotionAvailable }

    private var motion = AirMotion()
    private var latest: TimeInterval?

    func start(speed: Double, move: @escaping (_ dx: Double, _ dy: Double) -> Void) {
        motion.reset()
        latest = nil
        Self.manager.deviceMotionUpdateInterval = 1 / 100
        Self.manager.startDeviceMotionUpdates(to: .main) { [weak self] sample, _ in
            guard let self, let sample else { return }
            defer { latest = sample.timestamp }
            guard let latest else { return }
            let delta = motion.pointerDelta(
                rotation: Vector3(x: sample.rotationRate.x, y: sample.rotationRate.y, z: sample.rotationRate.z),
                gravity: Vector3(x: sample.gravity.x, y: sample.gravity.y, z: sample.gravity.z),
                duration: min(sample.timestamp - latest, 0.05), speed: speed)
            if delta != (0, 0) { move(delta.dx, delta.dy) }
        }
    }

    func stop() {
        Self.manager.stopDeviceMotionUpdates()
    }
}
