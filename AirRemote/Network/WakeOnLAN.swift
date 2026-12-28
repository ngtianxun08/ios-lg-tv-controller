import Foundation

/// Asks a TV that is off to turn on.
enum WakeOnLAN {
    /// iOS only lets apps broadcast with a permission Apple grants on request, so
    /// usually just the packet addressed to the TV itself gets out. TVs in standby
    /// answer to it as long as "Turn on via Wi-Fi" is enabled.
    static func send(to tv: SavedTV, port: UInt16 = 9) {
        let socket = Darwin.socket(AF_INET, SOCK_DGRAM, 0)
        guard socket >= 0 else { return }
        defer { close(socket) }
        var enabled: Int32 = 1
        setsockopt(socket, SOL_SOCKET, SO_BROADCAST, &enabled, socklen_t(MemoryLayout<Int32>.size))

        let targets = [IPv4(tv.host)].compactMap { $0 } + LocalNetwork.current.map(\.broadcast) + [IPv4(bits: .max)]
        for packet in tv.macAddresses.compactMap(MagicPacket.bytes) {
            for target in targets {
                var address = sockaddr_in()
                address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
                address.sin_family = sa_family_t(AF_INET)
                address.sin_port = port.bigEndian
                address.sin_addr.s_addr = target.bits.bigEndian
                withUnsafePointer(to: &address) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        // Refused broadcasts are expected. The other packets may still arrive.
                        _ = sendto(socket, packet, packet.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                    }
                }
            }
        }
    }
}
