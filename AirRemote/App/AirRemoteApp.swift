import SwiftUI

@main
struct AirRemoteApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var remote = Remote(
        connector: .network,
        sendWakeUp: { WakeOnLAN.send(to: $0) },
        findHost: { await AddressScan(connector: .network).host(of: $0) })

    var body: some Scene {
        WindowGroup {
            RemoteScreen()
                .environment(remote)
                .preferredColorScheme(.dark)
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            switch phase {
            case .active: remote.resume()
            case .background: remote.suspend()
            // Also reported while an alert or Control Center covers the app. Stay connected.
            default: break
            }
        }
    }
}

extension TVConnector {
    static let network = TVConnector(open: NetworkSocket.open)
}
