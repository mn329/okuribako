import Foundation
import Testing
@testable import Okuribako

struct ShareCodeTests {
    @Test(arguments: ["K7QM3XPA", "K7QM-3XPA", " k7qm-3xpa \n", "k7qm 3xpa", "K7QMー3XPA"])
    func acceptsHowPeopleTypeIt(input: String) {
        #expect(ShareCode.normalize(input) == "K7QM3XPA")
    }

    @Test(arguments: ["", "K7QM", "K7QM-3XP0", "K7QM-3XPI", "K7QM-3XPAB", "あいうえおかきく"])
    func rejectsWhatCannotBeACode(input: String) {
        #expect(ShareCode.normalize(input) == nil)
    }

    @Test func generatesDistinctValidCodes() {
        let codes = (0..<200).map { _ in ShareCode.generate() }
        #expect(codes.allSatisfy { ShareCode.normalize($0) == $0 && $0.count == 8 })
        #expect(Set(codes).count == 200)
    }

    @Test func displaysInTwoGroups() {
        #expect(ShareCode.display("K7QM3XPA") == "K7QM-3XPA")
    }

    @Test func readsCodeFromLink() throws {
        #expect(ShareCode.link(for: "K7QM3XPA").absoluteString == "okuribako://receive/K7QM3XPA")
        #expect(ShareCode.code(from: URL(string: "okuribako://receive/k7qm-3xpa")!) == "K7QM3XPA")
        #expect(ShareCode.code(from: URL(string: "okuribako://receive/")!) == nil)
        #expect(ShareCode.code(from: URL(string: "https://example.com/K7QM3XPA")!) == nil)
    }
}
