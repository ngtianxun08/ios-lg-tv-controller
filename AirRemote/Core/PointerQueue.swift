/// Something to send on the TV's pointer socket.
enum PointerEvent: Hashable, Sendable {
    case move(dx: Double, dy: Double)
    case scroll(dx: Double, dy: Double)
    case click
    case press(RemoteKey)
}

/// Pointer events waiting to be sent, in order.
///
/// Movement arrives faster than Wi-Fi sometimes delivers it. Neighbouring moves
/// are merged so the pointer catches up in one step instead of lagging behind
/// the finger, while clicks and keys keep their place.
struct PointerQueue {
    private var events: [PointerEvent] = []
    // The TV works in whole pixels. What rounding drops is carried into the next
    // frame, otherwise slow, careful movement would never reach the TV at all.
    private var moveRemainder = (dx: 0.0, dy: 0.0)
    private var scrollRemainder = (dx: 0.0, dy: 0.0)

    var isEmpty: Bool { events.isEmpty }

    mutating func push(_ event: PointerEvent) {
        switch (events.last, event) {
        case let (.move(dx, dy), .move(newDX, newDY)):
            events[events.count - 1] = .move(dx: dx + newDX, dy: dy + newDY)
        case let (.scroll(dx, dy), .scroll(newDX, newDY)):
            events[events.count - 1] = .scroll(dx: dx + newDX, dy: dy + newDY)
        default:
            events.append(event)
        }
    }

    /// Removes the oldest event and returns the text to send for it. Events that
    /// round to nothing are skipped.
    mutating func popFrame() -> String? {
        while !events.isEmpty {
            switch events.removeFirst() {
            case let .move(dx, dy):
                if let (x, y) = Self.wholeStep(dx, dy, carrying: &moveRemainder) {
                    return "type:move\ndx:\(x)\ndy:\(y)\ndown:0\n\n"
                }
            case let .scroll(dx, dy):
                if let (x, y) = Self.wholeStep(dx, dy, carrying: &scrollRemainder) {
                    return "type:scroll\ndx:\(x)\ndy:\(y)\n\n"
                }
            case .click:
                return "type:click\n\n"
            case .press(let key):
                return "type:button\nname:\(key.rawValue)\n\n"
            }
        }
        return nil
    }

    private static func wholeStep(
        _ dx: Double, _ dy: Double, carrying remainder: inout (dx: Double, dy: Double)
    ) -> (Int, Int)? {
        let total = (dx: dx + remainder.dx, dy: dy + remainder.dy)
        let whole = (dx: total.dx.rounded(.towardZero), dy: total.dy.rounded(.towardZero))
        remainder = (total.dx - whole.dx, total.dy - whole.dy)
        return whole.dx == 0 && whole.dy == 0 ? nil : (Int(whole.dx), Int(whole.dy))
    }
}
