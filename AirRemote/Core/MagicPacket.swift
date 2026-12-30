/// The Wake-on-LAN packet: six `FF` bytes, then the MAC address sixteen times.
enum MagicPacket {
    static func bytes(for macAddress: String) -> [UInt8]? {
        let digits = macAddress.filter(\.isHexDigit)
        let separators = macAddress.filter { !$0.isHexDigit }
        guard digits.count == 12, separators.allSatisfy({ ":-.".contains($0) }) else { return nil }
        var mac: [UInt8] = []
        var rest = Substring(digits)
        while !rest.isEmpty {
            guard let byte = UInt8(rest.prefix(2), radix: 16) else { return nil }
            mac.append(byte)
            rest = rest.dropFirst(2)
        }
        return Array(repeating: 0xFF, count: 6) + Array(repeating: mac, count: 16).joined()
    }
}
