import Foundation
import Testing
@testable import Okuribako

struct GiftNotifierTests {
    @Test func namesEachSenderOnce() {
        #expect(GiftNotifier.messages(from: ["みなと", "あおい", "みなと"]) == ["みなとさんからプレゼントが届きました", "あおいさんからプレゼントが届きました"])
        #expect(GiftNotifier.messages(from: []).isEmpty)
    }
}
