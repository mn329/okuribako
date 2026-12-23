import Foundation
import Testing
@testable import Okuribako

@MainActor
struct BoxStoreTests {
    let fixture = StoreFixture()
    let photo = ProcessedPhoto(full: Data("full".utf8), thumb: Data("thumb".utf8))

    @Test func seedsSamplesOnlyOnce() async throws {
        let store = fixture.makeStore()
        store.seedIfNeeded()
        store.seedIfNeeded()
        #expect(store.boxes.map(\.title) == ["サンプルの箱", "3日後のおたのしみ"])
        #expect(store.boxes[0].canOpen(now: date("2026-12-22T10:00:00+09:00")))
        #expect(!store.boxes[1].canOpen(now: date("2026-12-22T10:00:00+09:00")))
        // 消したサンプルは次の起動で復活しない
        try await store.delete(store.boxes[0])
        let relaunched = fixture.makeStore()
        relaunched.seedIfNeeded()
        #expect(relaunched.boxes.map(\.title) == ["3日後のおたのしみ"])
    }

    @Test func keepsBoxesAcrossLaunches() throws {
        let store = fixture.makeStore()
        try store.add(makeBox(title: "残る箱"), photo: photo)
        let reloaded = fixture.makeStore()
        #expect(reloaded.boxes == store.boxes)
        let url = try #require(reloaded.photoURL(for: reloaded.boxes[0], thumbnail: false))
        #expect(try Data(contentsOf: url) == photo.full)
    }

    @Test func deletingRemovesPhotoFiles() async throws {
        let store = fixture.makeStore()
        try store.add(makeBox(), photo: photo)
        let full = try #require(store.photoURL(for: store.boxes[0], thumbnail: false))
        let thumb = try #require(store.photoURL(for: store.boxes[0], thumbnail: true))
        try await store.delete(store.boxes[0])
        #expect(store.boxes.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: full.path))
        #expect(!FileManager.default.fileExists(atPath: thumb.path))
    }

    @Test func markOpenedKeepsTheFirstOpening() throws {
        let store = fixture.makeStore()
        try store.add(makeBox(), photo: nil)
        try store.markOpened(store.boxes[0])
        #expect(fixture.makeStore().boxes[0].openedAt == date("2026-12-22T10:00:00+09:00"))
    }

    @Test func importsOwnBoxOnceAsReceived() async throws {
        let store = fixture.makeStore()
        try store.add(makeBox(title: "自分の箱"), photo: photo)
        let original = store.boxes[0]
        let data = try store.exportFile(original)

        let first = try await store.importFile(data)
        let received = try #require(store.boxes.first { $0.origin == .received })
        #expect(first == .added(received.id))
        #expect(received.id != original.id)
        #expect(received.title == "自分の箱")
        #expect(received.message == "本文")
        #expect(received.openedAt == nil)
        #expect(store.photoURL(for: received, thumbnail: true) != nil)

        #expect(try await store.importFile(data) == .duplicate(received.id))
        #expect(store.boxes.count == 2)
    }

    @Test func brokenFileLeavesBoxesUntouched() async throws {
        let store = fixture.makeStore()
        try store.add(makeBox(), photo: nil)
        await #expect(throws: OkuribakoFileError.unreadable) { try await store.importFile(Data("{".utf8)) }
        #expect(store.boxes.count == 1)
    }

    @Test func corruptIndexIsSetAsideInsteadOfOverwritten() throws {
        try FileManager.default.createDirectory(at: fixture.directory, withIntermediateDirectories: true)
        try Data("broken".utf8).write(to: fixture.directory.appending(path: "boxes.json"))
        let store = fixture.makeStore()
        #expect(store.boxes.isEmpty)
        try store.add(makeBox(), photo: nil)
        // もう一度壊れても、前に退避した分を消さない
        try Data("broken again".utf8).write(to: fixture.index)
        _ = fixture.makeStore()
        #expect(try fixture.setAside("boxes") == [Data("broken again".utf8), Data("broken".utf8)])
    }

    /// 箱は端末にしか無い。今だけ読めない一覧を、空の一覧で上書きしない
    @Test func lockedIndexIsNeitherMovedNorOverwritten() throws {
        let first = makeBox(title: "前からある箱"), second = makeBox(title: "新しい箱")
        try fixture.makeStore().add(first, photo: nil)
        let before = try Data(contentsOf: fixture.index)
        try fixture.setLocked(true, fixture.index)
        let store = fixture.makeStore()
        #expect(throws: (any Error).self) { try store.add(second, photo: photo) }
        try fixture.setLocked(false, fixture.index)
        #expect(try Data(contentsOf: fixture.index) == before)
        #expect(!FileManager.default.fileExists(atPath: fixture.persistence.photoURL("\(second.id.uuidString).jpg").path))
        // 読めるようになったら、前の箱も戻る
        try store.add(second, photo: nil)
        #expect(store.boxes.map(\.title) == ["前からある箱", "新しい箱"])
    }

    @Test func memoriesAreSavedExportedAndDeleted() async throws {
        let store = fixture.makeStore()
        let memories = [Data("one".utf8), Data("two".utf8)]
        try store.add(makeBox(), photo: photo, memories: memories)
        let saved = fixture.makeStore()
        let urls = saved.memoryURLs(for: saved.boxes[0])
        #expect(try urls.map { try Data(contentsOf: $0) } == memories)

        // ファイルで渡しても、同じ順で届く
        _ = try await saved.importFile(try saved.exportFile(saved.boxes[0]))
        #expect(try saved.memoryURLs(for: saved.boxes[1]).map { try Data(contentsOf: $0) } == memories)

        try await saved.delete(saved.boxes[0])
        #expect(!urls.isEmpty && urls.allSatisfy { !FileManager.default.fileExists(atPath: $0.path) })
    }

    @Test func fileWithTooManyMemoriesIsCutToTheLimit() async throws {
        let store = fixture.makeStore()
        let file = OkuribakoFile(box: makeBox(), photoJPEG: nil, memories: (0..<50).map { Data([$0]) })
        _ = try await store.importFile(file.encoded())
        #expect(store.memoryURLs(for: store.boxes[0]).count == 6)
    }

    /// 思い出の写真に対応する前に保存した一覧も、そのまま読める
    @Test func readsBoxesSavedBeforeMemoriesExisted() throws {
        let json = """
        [{"id":"5C7B0C0E-7C7B-4B1C-9F6E-0D8C3C1B2A11","title":"前の箱","message":"本文","openDate":"2026-12-24T15:00:00Z","color":"red",
          "origin":"created","createdAt":"2026-12-22T01:00:00Z","isContentFetched":true}]
        """
        try FileManager.default.createDirectory(at: fixture.directory, withIntermediateDirectories: true)
        try Data(json.utf8).write(to: fixture.directory.appending(path: "boxes.json"))
        let store = fixture.makeStore()
        #expect(store.boxes.map(\.title) == ["前の箱"])
        #expect(store.memoryURLs(for: try #require(store.boxes.first)).isEmpty)
    }

    @Test func tellsAboutEveryChange() async throws {
        var seen: [[String]] = []
        let store = BoxStore(
            persistence: fixture.persistence, defaults: fixture.defaults, now: { .now },
            onChange: { seen.append($0.map(\.title)) }
        )
        try store.add(makeBox(title: "A"), photo: nil)
        try await store.delete(store.boxes[0])
        #expect(seen == [[], ["A"], []])
    }
}
