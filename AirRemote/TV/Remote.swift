import Foundation
import Observation

/// The remote control: which TV it talks to and what that TV is doing.
///
/// The connection looks after itself. It comes back after Wi-Fi hiccups and when
/// the TV is switched on again. What the user can do is in `RemoteCommands.swift`.
@MainActor @Observable
final class Remote {
    enum Status: Hashable {
        /// No TV has been chosen yet.
        case noTV
        case connecting
        /// The TV is asking its viewer whether this phone may control it.
        case awaitingApproval(PairingMethod)
        case connected
        /// The TV was asked to turn on and hasn't answered yet.
        case waking
        case off
        case failed(ConnectionError)

        var isAwaitingApproval: Bool {
            if case .awaitingApproval = self { true } else { false }
        }
    }

    private(set) var status = Status.noTV
    private(set) var tv: SavedTV?
    private(set) var savedTVs: [SavedTV] { didSet { store.tvs = savedTVs } }
    private(set) var state = TVState()
    /// Something to tell the user briefly, usually what didn't work.
    var notice: String?

    @ObservationIgnored private(set) var connection: TVConnection?
    /// How long a TV may take to answer after it was asked to turn on.
    @ObservationIgnored var wakeLimit = Duration.seconds(25)
    /// How long a TV may claim to be on after it was asked to turn off.
    @ObservationIgnored var shutdownLimit = Duration.seconds(8)
    /// How long the TV may take to connect headphones. Its own menu waits as long.
    @ObservationIgnored var bluetoothLimit = Duration.seconds(30)

    @ObservationIgnored private let connector: TVConnector
    @ObservationIgnored private let sendWakeUp: @Sendable (SavedTV) async -> Void
    @ObservationIgnored private let findHost: @Sendable (SavedTV) async -> String?
    @ObservationIgnored private let store: TVStore

    @ObservationIgnored private var session: Task<Void, Never>?
    @ObservationIgnored private var wakeUp: Task<Void, Never>?
    /// A press of the power button that waits until we know whether the TV is on.
    @ObservationIgnored var powerPress: Task<Void, Never>?
    /// Runs while the TV is turning off. Its claims to be on are ignored until then.
    @ObservationIgnored var shutdown: Task<Void, Never>?
    @ObservationIgnored private var enteredPIN: AsyncStream<String>.Continuation?
    /// Commands given while the connection was being made.
    @ObservationIgnored private var waiting: [(expires: ContinuousClock.Instant, run: (TVConnection) -> Void)] = []

    /// - Parameters:
    ///   - sendWakeUp: Sends Wake-on-LAN packets to a TV.
    ///   - findHost: Looks for a TV that is no longer at its last address.
    init(
        connector: TVConnector,
        sendWakeUp: @escaping @Sendable (SavedTV) async -> Void,
        findHost: @escaping @Sendable (SavedTV) async -> String?,
        store: TVStore = TVStore()
    ) {
        self.connector = connector
        self.sendWakeUp = sendWakeUp
        self.findHost = findHost
        self.store = store
        savedTVs = store.tvs
        tv = savedTVs.first { $0.id == store.selectedID } ?? savedTVs.first
        if tv != nil { status = .connecting }
    }

    // MARK: Choosing a TV

    func select(_ found: FoundTV) {
        if var known = savedTVs.first(where: { $0.id == found.id }) {
            known.host = found.host
            select(known)
        } else {
            select(SavedTV(uuid: found.uuid, name: found.name, host: found.host))
        }
    }

    func select(host: String) {
        select(savedTVs.first { $0.host == host } ?? SavedTV(name: FoundTV.unknownName, host: host))
    }

    func select(_ tv: SavedTV) {
        if tv.id != self.tv?.id { state = TVState() }
        self.tv = tv
        store.selectedID = tv.id
        status = .connecting
        start()
    }

    func forget(_ tv: SavedTV) {
        savedTVs.removeAll { $0.id == tv.id }
        if tv.id == self.tv?.id { deselect() }
    }

    private func deselect() {
        stop()
        tv = nil
        store.selectedID = nil
        state = TVState()
        status = .noTV
    }

    // MARK: Pairing

    /// Asks the TV to show a code instead of a question, for when its own remote isn't at hand.
    func pairWithPIN() {
        status = .connecting
        start(.pin)
    }

    func enter(pin: String) {
        enteredPIN?.yield(pin)
    }

    func cancelPairing() {
        if let tv, savedTVs.contains(where: { $0.id == tv.id }) {
            stop()
            status = .failed(.declined)
        } else {
            deselect()
        }
    }

    private func waitForApproval(_ method: PairingMethod) async -> String? {
        status = .awaitingApproval(method)
        guard method == .pin else { return nil }
        let (pins, input) = AsyncStream.makeStream(of: String.self)
        enteredPIN = input
        defer { enteredPIN = nil }
        for await pin in pins {
            status = .connecting
            return pin
        }
        return nil
    }

    // MARK: Staying connected

    /// Connects when the app comes to the front.
    func resume() {
        guard session == nil, tv != nil else { return }
        // Asking again puts a question on the TV screen. Leave that to the user.
        if case .failed(let error) = status, !error.isTransient { return }
        start()
    }

    /// Disconnects when the app leaves the screen. iOS would cut the connection soon anyway.
    func suspend() {
        stop()
        switch status {
        case .connected, .awaitingApproval: status = .connecting
        case .waking: status = .off
        default: break
        }
    }

    func retry() {
        status = .connecting
        start()
    }

    private func start(_ method: PairingMethod = .prompt) {
        let previous = session
        stop()
        session = Task {
            // Two sessions at once would put two questions on the TV screen.
            await previous?.value
            await stayConnected(method)
        }
    }

    private func stop() {
        session?.cancel()
        session = nil
        wakeUp?.cancel()
        wakeUp = nil
        waiting = []
        connection?.pointer.close()
        connection = nil
    }

    private func stayConnected(_ method: PairingMethod) async {
        let clock = ContinuousClock()
        var lostContact = clock.now
        var lastSearch: ContinuousClock.Instant?
        var failures = 0
        while !Task.isCancelled, let tv {
            do {
                let connection = try await connector.connect(to: tv, method: method) { [weak self] method in
                    await self?.waitForApproval(method)
                }
                await use(connection)
                if Task.isCancelled { return }
                if status == .connected { status = .connecting }
                lostContact = clock.now
                failures = 0
            } catch {
                if Task.isCancelled { return }
                let error = error as? ConnectionError ?? .unreachable
                guard error.isTransient else {
                    status = .failed(error)
                    return
                }
                failures += 1
                // Wi-Fi may still be waking up along with the phone. Don't alarm anyone right away.
                let isPersistent = clock.now - lostContact > .seconds(3)
                if status != .off, status != .waking, isPersistent || error == .localNetworkDenied {
                    status = .failed(error)
                    waiting = []
                }
                // The router may have given the TV a new address.
                if isPersistent, error == .unreachable, lastSearch.map({ clock.now - $0 > .seconds(60) }) ?? true {
                    lastSearch = clock.now
                    if let host = await findHost(tv), !Task.isCancelled {
                        self.tv?.host = host
                        continue
                    }
                }
            }
            let pause = status == .waking ? 1 : min(max(failures, 1), 5)
            try? await Task.sleep(for: .seconds(pause))
        }
    }

    /// Follows what the TV does until the connection ends.
    private func use(_ connection: TVConnection) async {
        guard !Task.isCancelled else { return await connection.client.close() }
        self.connection = connection
        remember(connection)
        state.power = .on
        receive(connection.power ?? [:], from: connection) { $0.apply(power: $1) }
        updateStatus()

        let client = connection.client
        connection.pointer.onFailure = { [weak self] in
            Task {
                await client.closeIfUnresponsive()
                guard let self, self.connection === connection, self.status == .connected else { return }
                self.notice = "The TV didn't accept that. Removing and pairing it again may help."
            }
        }
        connection.keyboard.onFailure = { [weak self] in
            self?.notice = "Select a text field on the TV first."
        }
        let commands = waiting.filter { $0.expires > .now }
        waiting = []
        for command in commands where status == .connected { command.run(connection) }

        await withTaskGroup(of: Void.self) { group in
            group.addTask { await connection.pointer.warmUp() }
            group.addTask { await client.closeWhenUnresponsive() }
            for (uri, apply) in Self.feeds {
                group.addTask {
                    await client.follow(uri) { payload in await self.receive(payload, from: connection, apply) }
                }
            }
            await client.waitUntilClosed()
            group.cancelAll()
        }
        connection.pointer.close()
        await client.close()
        if self.connection === connection { self.connection = nil }
    }

    private static let feeds: [(uri: String, apply: @Sendable (inout TVState, JSON) -> Void)] = [
        (SSAPURI.powerState, { $0.apply(power: $1) }),
        (SSAPURI.volume, { $0.apply(volume: $1) }),
        (SSAPURI.foregroundApp, { $0.foregroundAppID = $1["appId"]?.string }),
        (SSAPURI.keyboard, { $0.apply(keyboard: $1) }),
        (SSAPURI.launchPoints, { $0.apply(launchPoints: $1) }),
        (SSAPURI.inputs, { $0.apply(inputs: $1) }),
        (SSAPURI.bluetoothDevices, { $0.apply(bluetooth: $1) }),
    ]

    func receive(_ payload: JSON, from source: TVConnection, _ apply: (inout TVState, JSON) -> Void) {
        guard connection === source else { return }
        var updated = state
        apply(&updated, payload)
        if shutdown != nil { updated.power = .off }
        update(updated)
    }

    func update(_ newState: TVState) {
        guard newState != state else { return }
        // What was typed belongs to the text field that just lost focus.
        if state.isTextFieldFocused, !newState.isTextFieldFocused { connection?.keyboard.startOver() }
        state = newState
        updateStatus()
    }

    private func updateStatus() {
        guard connection != nil else { return }
        if state.power != .off {
            status = .connected
        } else if status != .waking {
            status = .off
        }
    }

    private func remember(_ connection: TVConnection) {
        guard var tv else { return }
        let old = tv.id
        tv.uuid = connection.tv.uuid ?? tv.uuid
        tv.clientKey = connection.clientKey
        if tv.name == FoundTV.unknownName { tv.name = connection.tv.name }
        if !connection.macAddresses.isEmpty { tv.macAddresses = connection.macAddresses }
        self.tv = tv
        store.selectedID = tv.id

        var tvs = savedTVs
        if let index = tvs.firstIndex(where: { $0.id == old || $0.id == tv.id }) {
            tvs[index] = tv
        } else {
            tvs.append(tv)
        }
        if tvs != savedTVs { savedTVs = tvs }
    }

    // MARK: Turning on

    func wake() {
        guard let tv else { return }
        shutdown?.cancel()
        shutdown = nil
        if connection == nil { start() }
        status = .waking
        wakeUp?.cancel()
        wakeUp = Task {
            let deadline = ContinuousClock.now + wakeLimit
            while ContinuousClock.now < deadline, status == .waking, !Task.isCancelled {
                // A TV in standby may still be connected. One that is fully off only hears Wake-on-LAN.
                if let client = connection?.client { Task { try? await client.request(SSAPURI.turnOn) } }
                await sendWakeUp(self.tv ?? tv)
                try? await Task.sleep(for: .seconds(2))
            }
            guard status == .waking, !Task.isCancelled else { return }
            status = .off
            notice = "The TV didn't turn on. Check that it may be turned on over Wi-Fi in its settings."
        }
    }

    // MARK: Commands

    /// Runs a command on the TV. One given while the app is still connecting,
    /// right after opening it, runs as soon as the TV answers.
    func perform(_ command: @escaping (TVConnection) -> Void) {
        if let connection, status == .connected {
            command(connection)
        } else if status == .connecting {
            waiting.append((.now + .seconds(5), command))
        }
    }
}
