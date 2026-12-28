import Testing
@testable import AirRemote

@Suite struct LocalNetworkTests {
    @Test(arguments: ["192.168.1.20", "0.0.0.0", "255.255.255.255"])
    func parsesAddresses(text: String) {
        #expect(IPv4(text)?.description == text)
    }

    @Test(arguments: ["", "1.2.3", "1.2.3.4.5", "256.1.1.1", "1.2.3.x", "1..2.3", "+1.2.3.4", " 1.2.3.4", "1.2.3.0004"])
    func rejectsAnythingElse(text: String) {
        #expect(IPv4(text) == nil)
    }

    private func network(_ address: String, _ mask: String) throws -> LocalNetwork {
        LocalNetwork(address: try #require(IPv4(address)), mask: try #require(IPv4(mask)))
    }

    @Test func scansTheWholeHomeNetworkStartingNearby() throws {
        let network = try network("192.168.1.23", "255.255.255.0")
        let candidates = network.candidates.map(\.description)
        #expect(candidates.count == 254)
        #expect(Set(candidates.prefix(3)) == ["192.168.1.22", "192.168.1.23", "192.168.1.24"])
        #expect(!candidates.contains("192.168.1.0") && !candidates.contains("192.168.1.255"))
        #expect(network.broadcast.description == "192.168.1.255")
    }

    @Test func handlesPersonalHotspotAndHugeNetworks() throws {
        #expect(try network("172.20.10.1", "255.255.255.240").candidates.count == 14)
        let office = try network("10.4.7.9", "255.0.0.0").candidates
        #expect(office.count == 254)
        #expect(office.allSatisfy { $0.description.hasPrefix("10.4.7.") })
        #expect(try network("10.0.0.1", "255.255.255.255").candidates.isEmpty)
    }

    @Test func magicPacketRepeatsTheAddressSixteenTimes() throws {
        let packet = try #require(MagicPacket.bytes(for: "a8:23:FE:01:02:0f"))
        #expect(packet.count == 102)
        #expect(packet.prefix(6).allSatisfy { $0 == 0xFF })
        #expect(Array(packet[6..<12]) == [0xA8, 0x23, 0xFE, 0x01, 0x02, 0x0F])
        #expect(Array(packet.suffix(6)) == [0xA8, 0x23, 0xFE, 0x01, 0x02, 0x0F])
        #expect(MagicPacket.bytes(for: "a823fe01020f") == packet)
        #expect(MagicPacket.bytes(for: "a8:23:fe") == nil)
        #expect(MagicPacket.bytes(for: "not a mac addr") == nil)
    }
}
