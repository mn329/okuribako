import Foundation
import Testing
@testable import Okuribako

struct OkuribakoFileTests {
    @Test func roundTripsContents() throws {
        let box = makeBox(title: "メリークリスマス", message: "いつもありがとう\n来年も🎁")
        let photo = Data([0xFF, 0xD8, 0x01])
        let file = try OkuribakoFile.decode(OkuribakoFile(box: box, photoJPEG: photo).encoded())
        #expect(file.id == box.id)
        #expect(file.title == "メリークリスマス")
        #expect(file.message == "いつもありがとう\n来年も🎁")
        #expect(file.openDate == box.openDate)
        #expect(file.color == .green)
        #expect(file.photoJPEG == photo)
    }

    @Test func roundTripsMemoriesInOrder() throws {
        let memories = [Data([1]), Data([2]), Data([3])]
        let data = try OkuribakoFile(box: makeBox(), photoJPEG: nil, memories: memories).encoded()
        let file = try OkuribakoFile.decode(data)
        #expect(file.memories == memories)
        // 古いアプリが、写真を黙って落とさないようにする
        #expect(file.schemaVersion == 2)
    }

    /// 思い出が無ければ、これまでの形式のまま
    @Test func staysOnTheOldFormatWithoutMemories() throws {
        let file = try OkuribakoFile.decode(OkuribakoFile(box: makeBox(), photoJPEG: nil).encoded())
        #expect(file.schemaVersion == 1)
        #expect(file.memories == nil)
    }

    @Test(arguments: ["", "{", "{}", #"{"schemaVersion":1,"title":"x"}"#])
    func rejectsBrokenData(text: String) {
        #expect(throws: OkuribakoFileError.unreadable) { try OkuribakoFile.decode(Data(text.utf8)) }
    }

    @Test func rejectsNewerSchema() {
        let json = Data(#"{"schemaVersion":3,"somethingNew":true}"#.utf8)
        #expect(throws: OkuribakoFileError.unsupportedVersion) { try OkuribakoFile.decode(json) }
    }
}
