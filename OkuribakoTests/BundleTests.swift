import Foundation
import Testing
import UniformTypeIdentifiers
@testable import Okuribako

struct BundleTests {
    @Test func okuribakoFileTypeIsRegistered() throws {
        let type = try #require(UTType("com.mn329.okuribako"))
        #expect(type.conforms(to: .json))
        #expect(type.preferredFilenameExtension == "okuribako")
    }
}
