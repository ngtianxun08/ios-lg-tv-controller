/// An IPv4 address.
struct IPv4: Hashable, Sendable, CustomStringConvertible {
    var bits: UInt32

    init(bits: UInt32) { self.bits = bits }

    init?(_ text: String) {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        bits = 0
        for part in parts {
            guard (1...3).contains(part.count), part.allSatisfy({ "0"..."9" ~= $0 }), let octet = UInt8(part) else {
                return nil
            }
            bits = bits << 8 | UInt32(octet)
        }
    }

    var description: String {
        [24, 16, 8, 0].map { String(bits >> $0 & 0xFF) }.joined(separator: ".")
    }
}

/// This phone's place in a local network.
struct LocalNetwork: Hashable, Sendable {
    var address: IPv4
    var mask: IPv4

    var broadcast: IPv4 { IPv4(bits: address.bits | ~mask.bits) }

    /// Addresses worth checking for a TV, nearest to this phone first: routers
    /// hand out neighbouring addresses, so the TV usually turns up early.
    /// Networks larger than a /22 are narrowed to the phone's own /24.
    var candidates: [IPv4] {
        let mask = ~self.mask.bits > 0x3FF ? 0xFFFF_FF00 : self.mask.bits
        let first = address.bits & mask, last = first | ~mask
        guard last - first >= 2 else { return [] }
        return (first + 1...last - 1)
            .sorted { distance(to: $0) < distance(to: $1) }
            .map(IPv4.init(bits:))
    }

    private func distance(to other: UInt32) -> UInt32 {
        other > address.bits ? other - address.bits : address.bits - other
    }
}
