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

    @Test func friendsExchangeBoxesUntilRemoved() async throws {
        let tag = "\(UInt32.random(in: 100_000...999_999))"
        let a = FirebaseBootstrap.emulator(name: "fa-\(tag)"), b = FirebaseBootstrap.emulator(name: "fb-\(tag)")
        try await FirebaseAccount(a).link(google("fa\(tag)"))
        try await FirebaseAccount(b).link(google("fb\(tag)"))
        let codeA = ShareCode.generate(), codeB = ShareCode.generate()
        try await a.publish(Profile(name: "あおい", code: codeA))
        try await b.publish(Profile(name: "みなみ", code: codeB))
        await #expect(throws: DeliveryError.codeTaken) { try await a.publish(Profile(name: "横取り", code: codeB)) }
        await #expect(throws: FriendError.notFound) { try await a.lookup(code: ShareCode.generate()) }

        let friendB = try await a.lookup(code: codeB)
        #expect(friendB.name == "みなみ")
        try await a.add(friendB, code: codeB, myName: "あおい")
        #expect(try await a.friends() == [friendB])
        let friendA = try #require(try await b.friends().first)
        #expect(friendA.name == "あおい")

        // 追加した側にも、追加された側にも届けられる
        let box = try await a.sendNew(makeBox(openDate: .now.addingTimeInterval(3600)), content: BoxContent(message: "まだ"))
        try await a.notify(friendB, boxCode: box)
        try await a.notify(friendB, boxCode: box)
        #expect(try await b.inbox() == [InboxItem(code: box, from: friendA.id)])
        // 届いても、中身は開ける日まで見られない
        await #expect(throws: DeliveryError.notYetOpen) { try await b.fetchContent(for: b.receive(code: box)) }
        try await b.clear(InboxItem(code: box, from: friendA.id))
        #expect(try await b.inbox().isEmpty)
        let reply = try await b.sendNew(makeBox(), content: BoxContent(message: "お返し"))
        try await b.notify(friendA, boxCode: reply)
        #expect(try await a.inbox().map(\.code) == [reply])

        try await b.rename(to: "みなちゃん", for: [friendA])
        #expect(try await a.friends().map(\.name) == ["みなちゃん"])

        try await b.remove(friendA)
        #expect(try await b.friends().isEmpty)
        await #expect(throws: FriendError.refused) { try await a.notify(friendB, boxCode: box) }
        await #expect(throws: FriendError.refused) { try await a.add(friendB, code: codeB, myName: "あおい") }
        // 外した本人からなら、戻せる
        try await b.add(friendA, code: codeA, myName: "みなみ")
        try await a.notify(friendB, boxCode: box)

        try await a.leave(Profile(name: "あおい", code: codeA))
        #expect(try await a.friends().isEmpty)
        #expect(try await a.inbox().isEmpty)
        #expect(try await b.friends().isEmpty)
        await #expect(throws: FriendError.notFound) { try await b.lookup(code: codeA) }
        try await b.leave(Profile(name: "みなみ", code: codeB))
    }

    /// 通報とブロックが、本物のルールを通る。箱は、アカウントを消すときにまとめて消える
    @Test func reportsBlocksAndDeletesSentBoxes() async throws {
        let tag = "\(UInt32.random(in: 100_000...999_999))"
        let a = FirebaseBootstrap.emulator(name: "ra-\(tag)"), b = FirebaseBootstrap.emulator(name: "rb-\(tag)")
        let account = FirebaseAccount(a)
        try await account.link(google("ra\(tag)"))
        try await FirebaseAccount(b).link(google("rb\(tag)"))
        let me = Friend(id: try await a.signIn(), name: "あおい"), other = Friend(id: try await b.signIn(), name: "みなみ")
        try await b.request(me, myName: "みなみ")
        #expect(try await a.requests().map(\.id) == [other.id])
        try await a.report(.person(id: other.id), reason: .harassment)
        try await a.report(.person(id: other.id), reason: .other)
        try await a.block(other)
        #expect(try await a.requests().isEmpty)
        #expect(try await a.friends().isEmpty)
        #expect(try await a.blocked().map(\.id) == [other.id])
        await #expect(throws: FriendError.refused) { try await b.request(me, myName: "みなみ") }

        let first = try await a.sendNew(makeBox(), content: BoxContent(message: "1", memories: [Data([1])]))
        let second = try await a.sendNew(makeBox(), content: BoxContent(message: "2"))
        let kept = try await b.sendNew(makeBox(), content: BoxContent(message: "3"))
        try await a.report(.box(code: kept), reason: .inappropriate)
        var deleted: Set<String> = []
        try await account.deleteSentBoxes { deleted.insert($0) }
        #expect(deleted == [first, second])
        for code in [first, second] { await #expect(throws: DeliveryError.notFound) { try await b.receive(code: code) } }
        _ = try await a.receive(code: kept)
    }

    private func google(_ name: String) -> SignInToken {
        .google(idToken: #"{"sub":"\#(name)","email":"\#(name)@example.com","email_verified":true}"#, accessToken: "")
    }

    /// 匿名 → ログイン → 別の端末 → 削除まで、同じ利用者でいられる
    @Test func accountFollowsThePersonToAnotherPhone() async throws {
        let name = "u\(UInt32.random(in: 1...9_999_999))"
        let phone = FirebaseBootstrap.emulator(name: "phone-\(name)"), other = FirebaseBootstrap.emulator(name: "other-\(name)")
        let account = FirebaseAccount(phone), otherAccount = FirebaseAccount(other)
        let anonymous = try await phone.signIn()
        let profile = Profile(name: "あおい", code: ShareCode.generate())
        // 匿名のままでは、フレンドの登録ができない
        await #expect(throws: (any Error).self) { try await phone.publish(profile) }
        var named = profile
        named.handle = name
        named.isListed = true

        #expect(account.provider == nil)
        try await account.link(google(name))
        #expect(account.provider == .google)
        #expect(try await phone.signIn() == anonymous)
        // ログインした直後に取れる
        try await phone.publish(named)
        let card = ProfileCard(bio: "よろしくね", icon: Data(repeating: 7, count: 50_000))
        try await phone.publish(card)
        try await phone.addDevice("token")
        try await phone.removeDevice("token")
        try await phone.addDevice("token")

        _ = try await other.signIn()
        await #expect(throws: AccountError.alreadyUsed) { try await otherAccount.link(google(name)) }
        // ログイン情報を失った端末には、アカウントの登録が残っている。片付けても、アカウントのものは消えない
        try await other.leave(named)
        try await otherAccount.switchToExisting()
        #expect(try await other.signIn() == anonymous)
        #expect(try await other.profile() == named)
        #expect(try await other.myCard() == card)
        #expect(try await other.cards(of: [anonymous, "nobody"]) == [anonymous: card])

        await #expect(throws: AccountError.mismatch) { try await otherAccount.confirm(google("someone-\(name)")) }
        try await otherAccount.confirm(google(name))
        try await other.leave(named)
        try await otherAccount.deleteUser()
        #expect(otherAccount.provider == nil)
        #expect(try await other.profile() == nil)
        #expect(try await other.cards(of: [anonymous]).isEmpty, "写真も消える")
    }

    @Test func findsPeopleAndWaitsForApproval() async throws {
        let tag = "\(UInt32.random(in: 100_000...999_999))"
        let a = FirebaseBootstrap.emulator(name: "a-\(tag)"), b = FirebaseBootstrap.emulator(name: "b-\(tag)")
        try await FirebaseAccount(a).link(google("a\(tag)"))
        try await FirebaseAccount(b).link(google("b\(tag)"))
        let profileA = Profile(name: "あおい", code: ShareCode.generate(), handle: "aoi\(tag)", isListed: false)
        var profileB = Profile(name: "みなみ", code: ShareCode.generate(), handle: "minami\(tag)", isListed: true)
        try await a.publish(profileA)
        try await b.publish(profileB)
        await #expect(throws: FriendError.handleTaken) {
            try await a.publish(Profile(name: "あおい", code: profileA.code, handle: profileB.handle, isListed: true))
        }

        // ID の途中でも見つかる。検索に出ない人は見つからない
        let found = try #require(try await a.search("nami\(tag)").first)
        #expect(found.handle == "minami\(tag)" && found.name == "みなみ")
        #expect(try await b.search("aoi\(tag)").isEmpty)

        let friendB = Friend(id: found.id, name: found.name)
        try await a.request(friendB, myName: "あおい")
        #expect(try await a.sentRequests() == [friendB])
        #expect(try await b.friends().isEmpty)
        let friendA = try #require(try await b.requests().first)
        try await b.approve(friendA, myName: "みなみ")
        #expect(try await b.requests().isEmpty)
        #expect(try await a.friends() == [friendB])
        #expect(try await b.friends() == [friendA])
        await #expect(throws: FriendError.refused) { try await a.request(friendB, myName: "あおい") }
        try await a.cancelRequest(to: friendB)

        // 外した本人が申請すると戻る。外された側は申請できない
        try await a.remove(friendB)
        await #expect(throws: FriendError.refused) { try await b.request(friendA, myName: "みなみ") }
        try await a.request(friendB, myName: "あおい")
        #expect(try await a.friends() == [friendB])

        // ID を変えると、前の ID は空く
        profileB.handle = "nana\(tag)"
        try await b.publish(profileB)
        #expect(try await a.search("minami\(tag)").isEmpty)
        #expect(try await a.search("nana\(tag)").count == 1)
        profileB.isListed = false
        try await b.publish(profileB)
        #expect(try await a.search("nana\(tag)").isEmpty)

        // 前のアカウントで送った箱は、届けられない理由を区別する
        let box = try await b.sendNew(makeBox(), content: BoxContent(message: "前の箱"))
        await #expect(throws: FriendError.notMyBox) { try await a.notify(friendB, boxCode: box) }

        try await a.leave(profileA)
        try await b.leave(profileB)
        #expect(try await b.profile() == nil)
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
