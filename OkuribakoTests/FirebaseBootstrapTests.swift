import Foundation
import Testing
@testable import Okuribako

struct FirebaseBootstrapTests {
    @Test func usesOnlyThisAppsConfiguration() {
        let id = "com.mn329.okuribako"
        #expect(FirebaseBootstrap.isUsable(plist: ["BUNDLE_ID": id], bundleID: id))
        #expect(!FirebaseBootstrap.isUsable(plist: ["BUNDLE_ID": "com.example.other"], bundleID: id))
        #expect(!FirebaseBootstrap.isUsable(plist: [:], bundleID: id))
        #expect(!FirebaseBootstrap.isUsable(plist: nil, bundleID: id))
    }
}
