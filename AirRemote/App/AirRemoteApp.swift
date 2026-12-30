import SwiftUI

@main
struct AirRemoteApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var remote = Remote(
        connector: .network,
        sendWakeUp: { WakeOnLAN.send(to: $0) },
        findHost: { await AddressScan(connector: .network).host(of: $0) })
    @State private var backgroundTime = BackgroundTime()

    var body: some Scene {
        WindowGroup {
            RemoteScreen()
                .environment(remote)
                .preferredColorScheme(.dark)
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            switch phase {
            case .active:
                backgroundTime.end()
                remote.resume()
            case .background where remote.status.isAwaitingApproval:
                // The viewer may be about to accept with another remote app. The TV
                // takes its question off the screen as soon as we disconnect.
                backgroundTime.begin { remote.suspend() }
            case .background:
                remote.suspend()
            // Also reported while an alert or Control Center covers the app. Stay connected.
            default: break
            }
        }
    }
}

extension TVConnector {
    static let network = TVConnector(open: NetworkSocket.open)
}
