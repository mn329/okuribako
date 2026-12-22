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

    @Test(arguments: ["", "{", "{}", #"{"schemaVersion":1,"title":"x"}"#])
    func rejectsBrokenData(text: String) {
        #expect(throws: OkuribakoFileError.unreadable) { try OkuribakoFile.decode(Data(text.utf8)) }
    }

    @Test func rejectsNewerSchema() {
        let json = Data(#"{"schemaVersion":2,"somethingNew":true}"#.utf8)
        #expect(throws: OkuribakoFileError.unsupportedVersion) { try OkuribakoFile.decode(json) }
    }
}
