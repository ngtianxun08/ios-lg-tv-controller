import Foundation
import Testing
@testable import AirRemote

@Test func appBundleDeclaresLocalNetworkUse() {
    #expect(Bundle.main.object(forInfoDictionaryKey: "NSLocalNetworkUsageDescription") != nil)
}
