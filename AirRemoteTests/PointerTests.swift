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

private extension PadFinger {
    /// Goes straight and steadily, stops for a moment and leaves. Returns what the TV gets.
    mutating func slide(
        _ dx: Double, _ dy: Double, in time: Double, stop: Double = 0.008, rest: Double = 1
    ) -> [PointerEvent] {
        let steps = (time * 120).rounded()
        touch(afterPause: rest)
        var events: [PointerEvent] = []
        for _ in 0..<Int(steps) {
            let event = move(dx: dx / steps, dy: dy / steps, duration: time / steps, pointerSpeed: 1)
            if let event { events.append(event) }
        }
        return events + lift(afterPause: stop)
    }
}

@Suite struct PadFingerTests {
    /// How far to the right the pointer gets.
    private func distance(_ events: [PointerEvent]) -> Double {
        var distance = 0.0
        for case let .move(dx, _) in events { distance += dx }
        return distance
    }

    @Test func aQuickSwipeIsAnArrowKey() {
        var finger = PadFinger()
        let up = finger.slide(0, -120, in: 0.15)
        #expect(up == [.press(.up)])
        let down = finger.slide(20, 120, in: 0.15)
        #expect(down == [.press(.down)])
        let left = finger.slide(-120, 30, in: 0.3)
        #expect(left == [.press(.left)])
        let right = finger.slide(120, -30, in: 0.08)
        #expect(right == [.press(.right)])
    }

    @Test func aSlideMovesThePointer() {
        var finger = PadFinger()
        let whole = 72 * PadMotion.pointerDelta(dx: 200.0 / 72, dy: 0, duration: 1.0 / 120, speed: 1).dx
        // At first it could still be a swipe, but nothing of that way gets lost.
        let first = finger.slide(200, 0, in: 0.6)
        #expect(first.count < 40)
        #expect(abs(distance(first) - whole) < 0.001)
        // From then on the pointer follows at once.
        let second = finger.slide(200, 0, in: 0.6)
        #expect(second.count == 72)
        #expect(abs(distance(second) - whole) < 0.001)
    }

    @Test func aPointerInUseGoesBackAfterASwipe() {
        var finger = PadFinger()
        _ = finger.slide(200, 0, in: 0.6)
        let events = finger.slide(100, 0, in: 0.15)
        #expect(events.count > 10)
        #expect(events.last == .press(.right))
        #expect(abs(distance(events)) < 0.001)
    }

    @Test func otherQuickMovementsMoveAPointerInUse() {
        var finger = PadFinger()
        _ = finger.slide(200, 0, in: 0.6)
        let stopping = finger.slide(100, 0, in: 0.15, stop: 0.08)
        let longer = finger.slide(100, 0, in: 0.3)
        let diagonal = finger.slide(80, 75, in: 0.15)
        for events in [stopping, longer, diagonal] {
            #expect(distance(events) > 100)
            #expect(!events.contains(.press(.right)))
        }
    }

    @Test func aPointerThatRestedIsHidden() {
        var finger = PadFinger()
        _ = finger.slide(200, 0, in: 0.6)
        let events = finger.slide(100, 0, in: 0.3, rest: 10)
        #expect(events == [.press(.right)])
    }

    @Test func aTapIsMeantForWhatMovedLast() {
        var finger = PadFinger()
        #expect(finger.tap == .click)
        _ = finger.slide(100, 0, in: 0.15)
        #expect(finger.tap == .press(.ok))

        // Slipping a little doesn't bring the pointer back.
        let slip = finger.slide(8, 0, in: 0.1)
        #expect(slip == [.press(.ok)])
        let short = finger.slide(20, 0, in: 0.1)
        #expect(short.isEmpty)

        _ = finger.slide(200, 0, in: 0.6)
        #expect(finger.tap == .click)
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
