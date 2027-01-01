import SwiftUI

/// Moves the TV's pointer with a finger or by pointing the phone, or its selection with swipes.
struct AirMousePanel: View {
    enum Control: String { case movement, pad, swipe }

    @AppStorage("pointerControl") private var control = Control.pad
    @State private var isShowingHelp = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                SegmentedToggle(
                    selection: $control, choices: [(.movement, "Movement"), (.pad, "Pad"), (.swipe, "Swipe")])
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
            case .pad: Pad(swipes: false)
            case .swipe: Pad(swipes: true)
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
            ("hand.tap", "Tap to click. Tap with two fingers to go back, with three for Home."),
            ("arrow.up.and.down", "Slide two fingers, or one along the right edge, to scroll."),
        ]
        case .swipe: [
            ("hand.draw", "Swipe to move the selection. Keep the finger down to go on."),
            ("hand.tap", "Tap for OK. Tap with two fingers to go back, with three for Home."),
            ("arrow.up.and.down", "Slide two fingers to scroll."),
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
            if control != .swipe {
                Text("Change the speed in Settings.").font(.footnote).foregroundStyle(Theme.faintInk)
            }
        }
        .font(.subheadline)
        .padding(20)
        .frame(width: 300)
        .background(Theme.key.ignoresSafeArea())
    }
}

/// A touchpad for the TV. A finger moves the pointer or, with swipes, the selection.
private struct Pad: View {
    @Environment(Remote.self) private var remote
    @AppStorage private var hasBeenUsed: Bool
    @State private var swipe = Swipe()
    /// The arrow key that repeats until the finger lifts.
    @State private var heldKey: RemoteKey?
    private let swipes: Bool
    private let preferences = Preferences()

    init(swipes: Bool) {
        self.swipes = swipes
        _hasBeenUsed = AppStorage(wrappedValue: false, swipes ? "hasSwiped" : "hasUsedPad")
    }

    var body: some View {
        TouchSurface(hasRail: !swipes) { event in
            switch event {
            case let .move(dx, dy, _) where swipes:
                guard let key = swipe.key(afterMoving: dx, dy) else { break }
                press(key)
                heldKey = key
            case let .move(dx, dy, duration):
                let delta = PadMotion.pointerDelta(dx: dx, dy: dy, duration: duration, speed: preferences.padSpeed)
                remote.movePointer(dx: delta.dx, dy: delta.dy)
            case let .scroll(dx, dy):
                heldKey = nil
                let direction = preferences.reversesScrolling ? -1.0 : 1
                remote.scroll(dx: dx * direction, dy: dy * direction)
            case .tap(fingers: 1): select()
            case .tap(fingers: 2): press(.back)
            case .tap(fingers: 3): press(.home)
            case .tap: break
            case .lift:
                swipe = Swipe()
                heldKey = nil
            }
            if !hasBeenUsed { hasBeenUsed = true }
        }
        .task(id: heldKey) {
            guard let heldKey else { return }
            await repeatWhileHeld { press(heldKey) }
        }
        .overlay(alignment: .trailing) { if !swipes { scrollRail } }
        .overlay { if swipes { arrows } }
        .overlay {
            if !hasBeenUsed {
                Text(swipes ? "Swipe to move, tap for OK" : "Slide to move, tap to click")
                    .font(.subheadline)
                    .foregroundStyle(Theme.faintInk)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(swipes ? "Swipe Pad" : "Touchpad")
        .accessibilityHint(
            swipes ? "Swipe to move the selection. Tap for OK." : "Slide to move the pointer. Tap to click.")
        .accessibilityAddTraits(.allowsDirectInteraction)
        .accessibilityAction { select() }
    }

    private func select() {
        if swipes { return press(.ok) }
        Haptics.tap()
        remote.click()
    }

    private func press(_ key: RemoteKey) {
        Haptics.tap()
        remote.press(key)
    }

    /// Marks the four directions. The one of a swipe lights up.
    private var arrows: some View {
        VStack {
            arrow(.up)
            Spacer()
            HStack {
                arrow(.left)
                Spacer()
                arrow(.right)
            }
            Spacer()
            arrow(.down)
        }
        .font(.title3.weight(.bold))
        .padding(18)
        .allowsHitTesting(false)
    }

    private func arrow(_ key: RemoteKey) -> some View {
        Image(systemName: key.symbol ?? "")
            .foregroundStyle(key == heldKey ? Theme.lavender : Theme.outline)
            .animation(.easeOut(duration: 0.2), value: heldKey)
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
