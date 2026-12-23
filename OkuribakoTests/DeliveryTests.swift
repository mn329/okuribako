import Foundation
import Testing
@testable import Okuribako

/// サーバーの代わり。渡された箱を覚えて返すだけ
@MainActor
final class FakeDelivery: BoxDelivery {
    var stored: [String: (box: Box, content: BoxContent)] = [:]
    var failure: DeliveryError?
    private(set) var fetchCount = 0

    /// 届いたのに、返事だけが途切れる
    var losesReply = false
    /// 最初の何回かは、他の人が使っているコードに当たる
    var collisions = 0
    /// true のあいだ、送信が終わらない
    var isStalled = false
    private(set) var sendCount = 0

    func send(_ box: Box, content: BoxContent, code: String) async throws {
        sendCount += 1
        while isStalled { try await Task.sleep(for: .milliseconds(5)) }
        if let failure { throw failure }
        if collisions > 0 {
            collisions -= 1
            throw DeliveryError.codeTaken
        }
        stored[code] = (box, content)
        if losesReply { throw DeliveryError.offline }
    }

    func receive(code: String) async throws -> Box {
        if let failure { throw failure }
        guard let box = stored[code]?.box else { throw DeliveryError.notFound }
        return Box(
            title: box.title, message: "", openDate: box.openDate, color: box.color,
            origin: .received, createdAt: box.createdAt, shareCode: code, isContentFetched: false
        )
    }

    func fetchContent(for box: Box) async throws -> BoxContent {
        fetchCount += 1
        if let failure { throw failure }
        guard let code = box.shareCode, let content = stored[code]?.content else { throw DeliveryError.notFound }
        return content
    }

    func delete(code: String) async throws {
        if let failure { throw failure }
        stored[code] = nil
    }

    private(set) var reports: [ReportTarget] = []
    func report(_ target: ReportTarget, reason: ReportReason) async throws {
        if let failure { throw failure }
        reports.append(target)
    }
}

@MainActor
struct DeliveryTests {
    let fixture = StoreFixture()
    let delivery = FakeDelivery()
    let photo = ProcessedPhoto(full: Data("full".utf8), thumb: Data("thumb".utf8))

    private func storeWithSentBox() async throws -> (BoxStore, code: String) {
        let store = fixture.makeStore(delivery: delivery)
        try store.add(makeBox(title: "送る箱", message: "ひみつ"), photo: photo)
        return (store, try await store.send(store.boxes[0]))
    }

    @Test func sendsContentAndRemembersTheCode() async throws {
        let (store, code) = try await storeWithSentBox()
        #expect(delivery.stored[code]?.content == BoxContent(message: "ひみつ", photoJPEG: Data("full".utf8)))
        #expect(fixture.makeStore().boxes[0].shareCode == code)
        // 2 回目は送り直さず、同じコードを使う
        #expect(try await store.send(store.boxes[0]) == code)
        #expect(delivery.stored.count == 1)
    }

    @Test func receivedBoxHasNoContentUntilOpened() async throws {
        let (store, code) = try await storeWithSentBox()
        let result = try await store.receive(code: code)
        let received = try #require(store.boxes.first { $0.origin == .received })
        #expect(result == .added(received.id))
        #expect(received.title == "送る箱")
        #expect(received.message.isEmpty)
        #expect(!received.isContentFetched)
        #expect(store.photoURL(for: received, thumbnail: false) == nil)
        #expect(delivery.fetchCount == 0)

        #expect(try await store.receive(code: code) == .duplicate(received.id))
        #expect(store.boxes.count == 2)
    }

    @Test func openingFetchesContentOnce() async throws {
        let (store, code) = try await storeWithSentBox()
        _ = try await store.receive(code: code)
        let prepared = try await store.prepareForOpening(store.boxes[1])
        #expect(prepared.message == "ひみつ")
        #expect(prepared.isContentFetched)
        let url = try #require(store.photoURL(for: prepared, thumbnail: false))
        #expect(try Data(contentsOf: url) == Data("full".utf8))
        #expect(fixture.makeStore().boxes[1] == prepared)

        // 以後は通信できなくても読める
        delivery.failure = .offline
        #expect(try await store.prepareForOpening(store.boxes[1]) == prepared)
        #expect(delivery.fetchCount == 1)
    }

    @Test func memoriesArriveWithTheContent() async throws {
        let store = fixture.makeStore(delivery: delivery)
        let memories = [Data("one".utf8), Data("two".utf8)]
        try store.add(makeBox(), photo: photo, memories: memories)
        let code = try await store.send(store.boxes[0])
        #expect(delivery.stored[code]?.content.memories == memories)

        _ = try await store.receive(code: code)
        #expect(store.memoryURLs(for: store.boxes[1]).isEmpty)
        let prepared = try await store.prepareForOpening(store.boxes[1])
        #expect(try store.memoryURLs(for: prepared).map { try Data(contentsOf: $0) } == memories)
    }

    /// 手紙の見た目も、開けるまでのお楽しみ
    @Test func letterStyleArrivesWithTheContent() async throws {
        let store = fixture.makeStore(delivery: delivery)
        var box = makeBox()
        box.letter = LetterStyle(paper: .night, effect: .snow)
        try store.add(box, photo: nil)
        _ = try await store.receive(code: try await store.send(box))
        #expect(store.boxes[1].letter == nil)
        #expect(try await store.prepareForOpening(store.boxes[1]).letter == box.letter)
        #expect(store.boxes[1].letter == box.letter)

        let file = try store.exportFile(box)
        try await store.delete(store.boxes[0])
        guard case .added(let id) = try await store.importFile(file) else { Issue.record("取り込めない"); return }
        #expect(store.boxes.first { $0.id == id }?.letter == box.letter)
    }

    @Test func openingOfflineLeavesTheBoxClosed() async throws {
        let (store, code) = try await storeWithSentBox()
        _ = try await store.receive(code: code)
        delivery.failure = .offline
        await #expect(throws: DeliveryError.offline) { try await store.prepareForOpening(store.boxes[1]) }
        #expect(!store.boxes[1].isContentFetched)
        #expect(store.boxes[1].openedAt == nil)
    }

    @Test func unknownCodeAddsNothing() async throws {
        let store = fixture.makeStore(delivery: delivery)
        await #expect(throws: DeliveryError.notFound) { try await store.receive(code: "ZZZZZZZZ") }
        #expect(store.boxes.isEmpty)
    }

    @Test func withoutFirebaseCodesAreUnavailable() async throws {
        let store = fixture.makeStore()
        #expect(!store.canDeliverByCode)
        try store.add(makeBox(), photo: nil)
        await #expect(throws: DeliveryError.unavailable) { try await store.send(store.boxes[0]) }
    }

    @Test func deletingASentBoxAlsoDeletesItFromTheServer() async throws {
        let (store, _) = try await storeWithSentBox()
        try await store.delete(store.boxes[0])
        #expect(delivery.stored.isEmpty)
        #expect(store.boxes.isEmpty)
    }

    @Test func failedServerDeletionKeepsTheBoxSoItCanBeRetried() async throws {
        let (store, _) = try await storeWithSentBox()
        delivery.failure = .offline
        await #expect(throws: DeliveryError.offline) { try await store.delete(store.boxes[0]) }
        #expect(store.boxes.count == 1)
    }

    /// 匿名 ID を失うとサーバー側は二度と消せない。端末に残り続けないようにする
    @Test func boxOwnedByALostAccountIsStillRemovedLocally() async throws {
        let (store, _) = try await storeWithSentBox()
        delivery.failure = .notOwner
        await #expect(throws: DeliveryError.notOwner) { try await store.delete(store.boxes[0]) }
        #expect(store.boxes.isEmpty)
    }

    @Test func deletingAReceivedBoxLeavesTheSendersCopy() async throws {
        let (store, code) = try await storeWithSentBox()
        _ = try await store.receive(code: code)
        try await store.delete(store.boxes[1])
        #expect(delivery.stored.count == 1)
    }

    // MARK: - 送信が途切れたとき・重なったとき

    @Test func retryAfterALostReplyKeepsOneCopyOnTheServer() async throws {
        let store = fixture.makeStore(delivery: delivery)
        try store.add(makeBox(), photo: nil)
        delivery.losesReply = true
        await #expect(throws: DeliveryError.offline) { try await store.send(store.boxes[0]) }

        // アプリを開き直してから送り直しても、同じ場所に送る
        delivery.losesReply = false
        let reopened = fixture.makeStore(delivery: delivery)
        let code = try await reopened.send(reopened.boxes[0])
        #expect(Array(delivery.stored.keys) == [code])
    }

    @Test func deletingAfterALostReplyLeavesNothingOnTheServer() async throws {
        let store = fixture.makeStore(delivery: delivery)
        try store.add(makeBox(), photo: nil)
        delivery.losesReply = true
        await #expect(throws: DeliveryError.offline) { try await store.send(store.boxes[0]) }
        #expect(delivery.stored.count == 1)
        try await store.delete(store.boxes[0])
        #expect(delivery.stored.isEmpty)
    }

    @Test func overlappingSendsShareOneUpload() async throws {
        let store = fixture.makeStore(delivery: delivery)
        try store.add(makeBox(), photo: nil)
        delivery.isStalled = true
        let box = store.boxes[0]
        let first = Task { try await store.send(box) }
        let second = Task { try await store.send(box) }
        try await Task.sleep(for: .milliseconds(50))
        delivery.isStalled = false
        #expect(try await first.value == second.value)
        #expect(delivery.sendCount == 1)
        #expect(delivery.stored.count == 1)
    }

    @Test func cannotDeleteWhileSending() async throws {
        let store = fixture.makeStore(delivery: delivery)
        try store.add(makeBox(), photo: nil)
        delivery.isStalled = true
        let box = store.boxes[0]
        let sending = Task { try await store.send(box) }
        try await Task.sleep(for: .milliseconds(50))
        await #expect(throws: DeliveryError.sending) { try await store.delete(box) }
        #expect(store.boxes.count == 1)
        delivery.isStalled = false
        _ = try await sending.value
        try await store.delete(store.boxes[0])
        #expect(delivery.stored.isEmpty)
    }

    @Test func takenCodeIsReplacedWithAnother() async throws {
        let store = fixture.makeStore(delivery: delivery)
        try store.add(makeBox(), photo: nil)
        delivery.collisions = 2
        let code = try await store.send(store.boxes[0])
        #expect(delivery.stored[code] != nil)
        #expect(store.boxes[0].shareCode == code)
    }

    @Test func openingADeletedBoxSaysTheSenderDeletedIt() {
        #expect(openingMessage(for: DeliveryError.notFound) == "送り主がこの箱を削除したため、開けられません。")
        #expect(openingMessage(for: DeliveryError.offline) == userMessage(for: DeliveryError.offline))
    }

    @Test func longestMessageAndLargestPhotoFitInOneDocument() {
        let content = BoxContent(message: String(repeating: "あ", count: 2000), photoJPEG: Data(count: 500_000))
        #expect(content.payloadSize > 666_668 + 6000)
        #expect(content.payloadSize < 1_000_000)
    }

    /// 通報した箱は、開ける前でも一覧から消える。送れなければ残す
    @Test func reportingABoxRemovesIt() async throws {
        let (_, code) = try await storeWithSentBox()
        let store = StoreFixture().makeStore(delivery: delivery)
        _ = try await store.receive(code: code)
        delivery.failure = .offline
        await #expect(throws: DeliveryError.offline) { try await store.report(store.boxes[0], reason: .inappropriate) }
        #expect(store.boxes.count == 1)
        delivery.failure = nil
        try await store.report(store.boxes[0], reason: .inappropriate)
        #expect(delivery.reports == [.box(code: code)] && store.boxes.isEmpty)
        // 送り主の箱は、サーバーに残る
        #expect(delivery.stored[code] != nil)
    }

    /// アカウントを消して箱がサーバーから無くなったら、同じ箱を新しいコードで送り直せる
    @Test func forgettingSentBoxesLetsThemBeSentAgain() async throws {
        let (store, code) = try await storeWithSentBox()
        try store.markDelivered(store.boxes[0], to: "friend")
        try store.forgetSent(code)
        #expect(store.boxes[0].shareCode == nil && store.boxes[0].deliveredTo == nil)
        #expect(try await store.send(store.boxes[0]) != code)
    }
}
