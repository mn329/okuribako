import Foundation
import Testing
@testable import Okuribako

/// Firebase エミュレータに対する結合テスト。`firebase/test-emulator.sh` から実行したときだけ動く
@MainActor
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["OKURIBAKO_EMULATOR"] != nil))
struct EmulatorTests {
    // 同じ端末の中で、送り手と受け手を別の匿名 ID にする
    static let sender = FirebaseBootstrap.emulator(name: "sender")
    static let receiver = FirebaseBootstrap.emulator(name: "receiver")

    @Test func deliversMessageAndPhotoOnceTheDayComes() async throws {
        let photo = Data((0..<480_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        let content = BoxContent(message: "メリークリスマス🎁\n来年もよろしく", photoJPEG: photo)
        let box = makeBox(title: "今日の箱", openDate: Date(timeIntervalSinceNow: -60).roundedToSecond)
        let code = try await Self.sender.sendNew(box, content: content)
        #expect(ShareCode.normalize(code) == code)

        let received = try await Self.receiver.receive(code: code)
        #expect(received.title == "今日の箱")
        #expect(received.color == .green)
        #expect(received.openDate == box.openDate)
        #expect(received.message.isEmpty)
        #expect(try await Self.receiver.fetchContent(for: received) == content)
    }

    @Test func deliversAndDeletesTheLargestBox() async throws {
        // いちばん大きい写真 1 枚と、思い出 6 枚
        let content = BoxContent(
            message: String(repeating: "あ", count: 2000), photoJPEG: Data(count: 500_000),
            memories: (0..<6).map { Data(repeating: $0, count: 150_000) },
            letter: LetterStyle(paper: .night, font: .round, effect: .snow)
        )
        let code = try await Self.sender.sendNew(makeBox(openDate: date("2026-01-01T00:00:00+09:00")), content: content)
        let received = try await Self.receiver.receive(code: code)
        #expect(try await Self.receiver.fetchContent(for: received) == content)
        try await Self.sender.delete(code: code)
        await #expect(throws: DeliveryError.notFound) { try await Self.receiver.fetchContent(for: received) }
    }

    @Test func hidesContentUntilTheDay() async throws {
        let code = try await Self.sender.sendNew(makeBox(openDate: .now.addingTimeInterval(3600)), content: BoxContent(message: "まだ"))
        let received = try await Self.receiver.receive(code: code)
        await #expect(throws: DeliveryError.notYetOpen) { try await Self.receiver.fetchContent(for: received) }
    }

    @Test func onlyTheSenderCanDelete() async throws {
        let code = try await Self.sender.sendNew(makeBox(openDate: date("2026-01-01T00:00:00+09:00")), content: BoxContent(message: "消す"))
        let received = try await Self.receiver.receive(code: code)
        await #expect(throws: DeliveryError.notOwner) { try await Self.receiver.delete(code: code) }
        try await Self.sender.delete(code: code)
        await #expect(throws: DeliveryError.notFound) { try await Self.receiver.receive(code: code) }
        await #expect(throws: DeliveryError.notFound) { try await Self.receiver.fetchContent(for: received) }
    }

    @Test func resendingWithTheSameCodeIsHarmless() async throws {
        let box = makeBox(openDate: date("2026-01-01T00:00:00+09:00")), content = BoxContent(message: "一度だけ")
        let code = try await Self.sender.sendNew(box, content: content)
        try await Self.sender.send(box, content: content, code: code)
        // 他の人は、同じコードを使えない
        await #expect(throws: DeliveryError.codeTaken) {
            try await Self.receiver.send(box, content: BoxContent(message: "横取り"), code: code)
        }
        let received = try await Self.receiver.receive(code: code)
        #expect(try await Self.receiver.fetchContent(for: received) == content)
    }

    @Test func unknownCodeIsNotFound() async {
        await #expect(throws: DeliveryError.notFound) { try await Self.receiver.receive(code: "ZZZZZZZZ") }
    }

    @Test func refusesOversizedBoxesBeforeSending() async {
        let content = BoxContent(message: "大きい", photoJPEG: Data(count: 800_000))
        await #expect(throws: DeliveryError.tooLarge) { try await Self.sender.sendNew(makeBox(), content: content) }
    }
}

/// エミュレータが無くても動く
@MainActor
struct OfflineTests {
    @Test(.timeLimit(.minutes(1))) func reportsOfflineWhenNothingAnswers() async {
        let delivery = FirebaseBootstrap.emulator(name: "offline", authPort: 9, firestorePort: 9)
        await #expect(throws: DeliveryError.offline) { try await delivery.receive(code: "K7QM3XPA") }
        await #expect(throws: DeliveryError.offline) { try await delivery.sendNew(makeBox(), content: BoxContent(message: "圏外")) }
    }
}

private extension Date {
    var roundedToSecond: Date { Date(timeIntervalSince1970: timeIntervalSince1970.rounded()) }
}

private extension FirestoreDelivery {
    func sendNew(_ box: Box, content: BoxContent) async throws -> String {
        let code = ShareCode.generate()
        try await send(box, content: content, code: code)
        return code
    }
}
