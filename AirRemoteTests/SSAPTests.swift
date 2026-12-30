import Testing
@testable import AirRemote

@Suite struct SSAPTests {
    @Test func requestIsWrittenTheWayTheTVExpects() throws {
        let message = SSAPMessage(.request, id: "7", uri: SSAPURI.launch, payload: ["id": "netflix", "count": 10])
        #expect(message.text == #"{"id":"7","payload":{"count":10,"id":"netflix"},"type":"request","uri":"ssap://system.launcher/launch"}"#)
    }

    @Test func numericIDsMatchTheStringsWeSend() {
        #expect(SSAPMessage(text: #"{"type":"response","id":12,"payload":{}}"#)?.id == "12")
    }

    @Test(arguments: ["", "not json", "[]", #"{"id":"1"}"#, #"{"type":"something-new","id":"1"}"#])
    func unknownMessagesAreIgnored(text: String) {
        #expect(SSAPMessage(text: text) == nil)
    }

    @Test func tvErrorsBecomeSwiftErrors() throws {
        let missing = try #require(SSAPMessage(text: #"{"type":"error","id":"1","error":"404 no such service or method","payload":{}}"#))
        #expect(throws: SSAPError.refused("404 no such service or method")) { try missing.result() }
        #expect(SSAPError.refused("404 no such service or method").isMissingService)
        #expect(!SSAPError.refused("401 insufficient permissions").isMissingService)

        let refused = try #require(SSAPMessage(text: #"{"type":"response","id":"1","payload":{"returnValue":false,"errorText":"No."}}"#))
        #expect(throws: SSAPError.refused("No.")) { try refused.result() }
    }

    @Test func registrationCarriesTheKeyOnlyWhenThereIsOne() {
        let first = Registration.payload(clientKey: nil, method: .prompt, signed: true)
        #expect(first["client-key"] == nil)
        #expect(first["pairingType"] == "PROMPT")

        let returning = Registration.payload(clientKey: "abc", method: .pin, signed: true)
        #expect(returning["client-key"] == "abc")
        #expect(returning["pairingType"] == "PIN")
    }

    @Test func unsignedManifestKeepsEveryPermission() throws {
        let signed = try #require(Registration.payload(clientKey: nil, method: .prompt, signed: true)["manifest"])
        let unsigned = try #require(Registration.payload(clientKey: nil, method: .prompt, signed: false)["manifest"])
        #expect(unsigned["signatures"] == nil)
        #expect(unsigned["signed"] == nil)

        let wanted = Set(signed["permissions"]?.array ?? []).union(signed["signed"]?["permissions"]?.array ?? [])
        #expect(Set(unsigned["permissions"]?.array ?? []) == wanted)
        #expect(wanted.contains("CONTROL_MOUSE_AND_KEYBOARD"))
    }
}
