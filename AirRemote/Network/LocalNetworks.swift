import Foundation

extension LocalNetwork {
    /// The networks this phone is part of: the Wi-Fi it uses or the hotspot it provides.
    static var current: [LocalNetwork] {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0 else { return [] }
        defer { freeifaddrs(first) }

        var networks: [LocalNetwork] = []
        var next = first
        while let interface = next?.pointee {
            next = interface.ifa_next
            let name = String(cString: interface.ifa_name)
            guard name.hasPrefix("en") || name.hasPrefix("bridge"),
                  let address = interface.ifa_addr, address.pointee.sa_family == sa_family_t(AF_INET),
                  let mask = interface.ifa_netmask
            else { continue }
            networks.append(LocalNetwork(address: IPv4(address), mask: IPv4(mask)))
        }
        return networks
    }
}

private extension IPv4 {
    init(_ address: UnsafeMutablePointer<sockaddr>) {
        self = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
            IPv4(bits: UInt32(bigEndian: $0.pointee.sin_addr.s_addr))
        }
    }
}
