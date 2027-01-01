import Testing
@testable import AirRemote

@Suite struct PointerQueueTests {
    private func frames(_ events: PointerEvent...) -> [String] {
        var queue = PointerQueue()
        for event in events { queue.push(event) }
        var frames: [String] = []
        while let frame = queue.popFrame() { frames.append(frame) }
        return frames
    }

    @Test func framesUseTheTVsFormat() {
        #expect(frames(.move(dx: 10, dy: -4)) == ["type:move\ndx:10\ndy:-4\ndown:0\n\n"])
        #expect(frames(.scroll(dx: 0, dy: 12)) == ["type:scroll\ndx:0\ndy:12\n\n"])
        #expect(frames(.click) == ["type:click\n\n"])
        #expect(frames(.press(.home)) == ["type:button\nname:HOME\n\n"])
    }

    @Test func movesMergeButNeverJumpOverAClick() {
        let result = frames(.move(dx: 1, dy: 1), .move(dx: 2, dy: 3), .click, .move(dx: 5, dy: 5))
        #expect(result == ["type:move\ndx:3\ndy:4\ndown:0\n\n", "type:click\n\n", "type:move\ndx:5\ndy:5\ndown:0\n\n"])
    }

    @Test func slowMovementIsNotRoundedAway() {
        var queue = PointerQueue()
        var travelled = 0
        for _ in 0..<100 {
            queue.push(.move(dx: 0.3, dy: 0))
            if let frame = queue.popFrame() {
                travelled += Int(frame.split(separator: "\n")[1].dropFirst(3)) ?? 0
            }
        }
        #expect((29...30).contains(travelled))
    }

    @Test func movementTooSmallToSendDoesNotBlockWhatFollows() {
        #expect(frames(.move(dx: 0.2, dy: 0.1), .press(.ok)) == ["type:button\nname:ENTER\n\n"])
    }
}

@Suite struct SwipeTests {
    /// The arrow keys for a finger that slides along straight lines. The phone reports it in small steps.
    private func keys(_ lines: (dx: Double, dy: Double)...) -> [RemoteKey] {
        var swipe = Swipe()
        var keys: [RemoteKey] = []
        for line in lines {
            for _ in 0..<10 {
                if let key = swipe.key(afterMoving: line.dx / 10, line.dy / 10) { keys.append(key) }
            }
        }
        return keys
    }

    @Test func aSwipeIsOneArrowHoweverLongItIs() {
        #expect(keys((0, -60)) == [.up])
        #expect(keys((10, 60)) == [.down])
        #expect(keys((-300, 20)) == [.left])
        #expect(keys((300, -20)) == [.right])
    }

    @Test func aFingerThatSlipsIsNoSwipe() {
        #expect(keys((20, 0)).isEmpty)
    }

    @Test func aFingerThatTurnsGoesOnInTheNewDirection() {
        #expect(keys((100, 0), (0, 100), (0, -100)) == [.right, .down, .up])
    }

    @Test func theCurveOfAThumbIsNoTurn() {
        #expect(keys((100, 0), (60, 40), (40, 60)) == [.right])
    }
}

@Suite struct PointerMotionTests {
    @Test func fastSwipesTravelFurtherPerPoint() {
        let slow = PadMotion.pointerDelta(dx: 1, dy: 0, duration: 1 / 60, speed: 1).dx
        let fast = PadMotion.pointerDelta(dx: 30, dy: 0, duration: 1 / 60, speed: 1).dx / 30
        #expect(slow > 1)
        #expect(fast > slow * 2)
    }

    @Test func padKeepsDirection() {
        let delta = PadMotion.pointerDelta(dx: -8, dy: 4, duration: 1 / 60, speed: 1)
        #expect(delta.dx < 0 && delta.dy > 0)
        #expect(abs(delta.dx / delta.dy + 2) < 0.0001)
    }

    private static let flat = Vector3(x: 0, y: 0, z: -1)
    private static let upright = Vector3(x: 0, y: -1, z: 0)

    /// Feeds a steady rotation long enough for the smoothing to settle.
    private func steady(_ rotation: Vector3, gravity: Vector3) -> (dx: Double, dy: Double) {
        var motion = AirMotion()
        var delta = (dx: 0.0, dy: 0.0)
        for _ in 0..<50 { delta = motion.pointerDelta(rotation: rotation, gravity: gravity, duration: 0.01, speed: 1) }
        return delta
    }

    @Test func turningLeftMovesLeftHoweverThePhoneIsHeld() {
        // Turning left is a counter-clockwise turn seen from above: around z when flat, around y when upright.
        #expect(steady(Vector3(x: 0, y: 0, z: 1), gravity: Self.flat).dx < -1)
        #expect(steady(Vector3(x: 0, y: 1, z: 0), gravity: Self.upright).dx < -1)
        #expect(abs(steady(Vector3(x: 0, y: 1, z: 0), gravity: Self.upright).dy) < 0.001)
    }

    @Test(arguments: [flat, upright])
    func tiltingUpMovesUp(gravity: Vector3) {
        let delta = steady(Vector3(x: 1, y: 0, z: 0), gravity: gravity)
        #expect(delta.dy < -1)
        #expect(abs(delta.dx) < 0.001)
    }

    @Test func aTiltedWristStillMovesLevel() {
        // Rolled 30° to the right, then turned left around the true vertical.
        let gravity = Vector3(x: 0.5, y: 0, z: -0.8660254)
        let delta = steady(Vector3(x: -0.5, y: 0, z: 0.8660254), gravity: gravity)
        #expect(delta.dx < -1)
        #expect(abs(delta.dy) < 0.001)
    }

    @Test func sensorNoiseDoesNotMoveThePointer() {
        let delta = steady(Vector3(x: 0.006, y: 0.004, z: -0.006), gravity: Self.flat)
        #expect(delta == (0, 0))
    }
}
