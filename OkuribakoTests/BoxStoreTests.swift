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
        let backup = fixture.directory.appending(path: "boxes.corrupt.json")
        #expect(try Data(contentsOf: backup) == Data("broken".utf8))
    }
}
