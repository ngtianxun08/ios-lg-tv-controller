import SwiftUI

/// Moves the TV's pointer, with a finger or by pointing the phone.
struct AirMousePanel: View {
    enum Control: String { case movement, pad }

    @AppStorage("pointerControl") private var control = Control.pad
    @State private var isShowingHelp = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                SegmentedToggle(selection: $control, choices: [(.movement, "Movement"), (.pad, "Pad")])
                Button { isShowingHelp = true } label: {
                    Image(systemName: "questionmark")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(Theme.rose, in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Help")
                .popover(isPresented: $isShowingHelp) {
                    PointerHelp(control: control)
                        .fontDesign(.rounded)
                        .presentationCompactAdaptation(.popover)
                }
            }
            .padding([.horizontal, .top], 18)

            switch control {
            case .movement: MotionPad()
            case .pad: Pad()
            }

            KeyStrip()
        }
    }
}

/// The keys needed most while pointing.
private struct KeyStrip: View {
    var body: some View {
        HStack(spacing: 0) {
            ForEach([RemoteKey.back, .home, .mute, .volumeDown, .volumeUp], id: \.self) { key in
                KeyButton(key) { isPressed in
                    Image(systemName: key.symbol ?? "")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(Theme.lavender)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background { if isPressed { Capsule().fill(Theme.key).padding(4) } }
                }
            }
        }
        .padding(.horizontal, 8)
        .overlay(alignment: .top) { Rectangle().fill(Theme.outline.opacity(0.6)).frame(height: 1).padding(.horizontal, 18) }
    }
}

private struct PointerHelp: View {
    let control: AirMousePanel.Control

    private var tips: [(symbol: String, text: String)] {
        switch control {
        case .pad: [
            ("hand.draw", "Slide a finger to move the pointer. Faster slides go further."),
            ("arrow.up.and.down.and.arrow.left.and.right", "A short, quick swipe works like an arrow key."),
            ("hand.tap", "Tap to click, or for OK after a swipe. Two fingers go back, three go home."),
            ("arrow.up.and.down", "Slide two fingers, or one along the right edge, to scroll."),
        ]
        case .movement: [
            ("iphone.gen3.radiowaves.left.and.right", "Hold a finger on the screen and point with the phone."),
            ("hand.raised", "Lift the finger to stop the pointer and get comfortable again."),
            ("hand.tap", "Tap to click."),
        ]
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(tips, id: \.text) { tip in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Image(systemName: tip.symbol)
                        .foregroundStyle(Theme.lavender)
                        .frame(width: 24)
                        .accessibilityHidden(true)
                    Text(tip.text).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                }
            }
            Text("Change the speed in Settings.").font(.footnote).foregroundStyle(Theme.faintInk)
        }
        .font(.subheadline)
        .padding(20)
        .frame(width: 300)
        .background(Theme.key.ignoresSafeArea())
    }
}

/// A touchpad for the TV. Quick swipes on it are arrow keys.
private struct Pad: View {
    @Environment(Remote.self) private var remote
    @AppStorage("hasUsedPad") private var hasUsedPad = false
    @State private var finger = PadFinger()
    @State private var swipe = (key: RemoteKey.up, count: 0)
    private let preferences = Preferences()

    var body: some View {
        TouchSurface { event in
            switch event {
            case let .touch(pause):
                finger.touch(afterPause: pause)
            case let .move(dx, dy, duration):
                let speed = preferences.padSpeed
                if let event = finger.move(dx: dx, dy: dy, duration: duration, pointerSpeed: speed) { send(event) }
            case let .lift(pause):
                for event in finger.lift(afterPause: pause) { send(event) }
            case .tap(fingers: 1): send(finger.tap)
            case .tap(fingers: 2): send(.press(.back))
            case .tap(fingers: 3): send(.press(.home))
            case .tap: break
            case let .scroll(dx, dy):
                let direction = preferences.reversesScrolling ? -1.0 : 1
                send(.scroll(dx: dx * direction, dy: dy * direction))
            }
            if !hasUsedPad { hasUsedPad = true }
        }
        .overlay(alignment: .trailing) { scrollRail }
        .overlay { swipedArrow }
        .overlay {
            if !hasUsedPad {
                Text("Slide to move, tap to click\nSwipe quickly for the arrow keys")
                    .font(.subheadline)
                    .foregroundStyle(Theme.faintInk)
                    .multilineTextAlignment(.center)
                    .lineSpacing(6)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Touchpad")
        .accessibilityHint("Slide to move the pointer. Tap to click. Swipe quickly for the arrow keys.")
        .accessibilityAddTraits(.allowsDirectInteraction)
        .accessibilityAction { send(finger.tap) }
    }

    private func send(_ event: PointerEvent) {
        switch event {
        case let .move(dx, dy):
            remote.movePointer(dx: dx, dy: dy)
        case let .scroll(dx, dy):
            remote.scroll(dx: dx, dy: dy)
        case .click:
            Haptics.tap()
            remote.click()
        case let .press(key):
            Haptics.tap()
            remote.press(key)
            if [.up, .down, .left, .right].contains(key) { swipe = (key, swipe.count + 1) }
        }
    }

    /// Flashes the direction of a swipe, because the pointer doesn't move with it.
    private var swipedArrow: some View {
        Image(systemName: swipe.key.symbol ?? "")
            .font(.system(size: 54, weight: .semibold))
            .foregroundStyle(Theme.lavender)
            .keyframeAnimator(initialValue: 0.0, trigger: swipe.count) { arrow, opacity in
                arrow.opacity(opacity)
            } keyframes: { _ in
                KeyframeTrack {
                    MoveKeyframe(1.0)
                    LinearKeyframe(0.0, duration: 0.5, timingCurve: .easeIn)
                }
            }
            .allowsHitTesting(false)
    }

    private var scrollRail: some View {
        VStack(spacing: 10) {
            Image(systemName: "chevron.up")
            Capsule().fill(Theme.outline).frame(width: 3, height: 90)
            Image(systemName: "chevron.down")
        }
        .font(.caption.weight(.bold))
        .foregroundStyle(Theme.outline)
        .frame(width: TouchSurfaceView.railWidth)
        .allowsHitTesting(false)
    }
}

/// Moves the pointer by pointing with the phone, like LG's Magic Remote.
private struct MotionPad: View {
    @Environment(Remote.self) private var remote
    @Environment(\.isEnabled) private var isEnabled
    @State private var tracker = MotionTracker()
    @State private var isMoving = false
    @State private var touched: Date?
    @GestureState private var isTouching = false
    private let preferences = Preferences()

    /// A shorter touch is a click. Waiting this long also keeps the jolt of the tap from moving the pointer.
    private static let tapDuration = 0.2

    var body: some View {
        ZStack {
            Color.clear
            Circle()
                .fill(Theme.raisedIndigo)
                .opacity(isMoving ? 1 : 0.55)
                .overlay {
                    VStack(spacing: 14) {
                        Image(systemName: "iphone.gen3.radiowaves.left.and.right").font(.system(size: 46, weight: .light))
                        Text(caption).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
                    }
                    .foregroundStyle(Theme.ink)
                    .padding(24)
                }
                .frame(maxWidth: 240, maxHeight: 240)
                .padding(24)
                .scaleEffect(isTouching ? 0.96 : 1)
                .animation(.snappy(duration: 0.2), value: isTouching)
                .animation(.easeOut(duration: 0.15), value: isMoving)
        }
        .contentShape(.rect)
        .gesture(
            DragGesture(minimumDistance: 0)
                .updating($isTouching) { _, state, _ in state = true }
                .onChanged { touched = touched ?? $0.time }
                .onEnded { touch in
                    if let touched, touch.time.timeIntervalSince(touched) < Self.tapDuration {
                        Haptics.tap()
                        remote.click()
                    }
                    touched = nil
                }
        )
        .task(id: [isTouching, preferences.holdsToMove, isEnabled]) { await followTouch() }
        .onDisappear { stop() }
        .accessibilityElement()
        .accessibilityLabel("Point with your iPhone")
        .accessibilityHint(caption)
        .accessibilityAddTraits(.allowsDirectInteraction)
        .accessibilityAction { remote.click() }
    }

    private var caption: String {
        if !MotionTracker.isAvailable { return "This device can't sense movement" }
        return preferences.holdsToMove ? "Hold and point\nTap to click" : "Point with your iPhone\nHold to pause, tap to click"
    }

    private func followTouch() async {
        if !isTouching { touched = nil }
        guard isEnabled, isTouching == preferences.holdsToMove else { return stop() }
        if isTouching, (try? await Task.sleep(for: .seconds(Self.tapDuration))) == nil { return }
        isMoving = true
        // Nobody touches the screen while pointing freely, so it would turn off.
        ScreenSleep.prevent(!preferences.holdsToMove, for: "pointing")
        tracker.start(speed: preferences.motionSpeed) { remote.movePointer(dx: $0, dy: $1) }
    }

    private func stop() {
        isMoving = false
        ScreenSleep.prevent(false, for: "pointing")
        tracker.stop()
    }
}

/// Keeps the screen on while something needs it.
@MainActor
enum ScreenSleep {
    private static var reasons: Set<String> = []

    static func prevent(_ isNeeded: Bool, for reason: String) {
        if isNeeded { reasons.insert(reason) } else { reasons.remove(reason) }
        UIApplication.shared.isIdleTimerDisabled = !reasons.isEmpty
    }
}
