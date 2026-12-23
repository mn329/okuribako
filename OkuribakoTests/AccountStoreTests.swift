import Foundation
import Testing
@testable import Okuribako

/// ユーザー ID だけを変える。空なら今のまま
private extension FriendStore {
    func setHandle(_ handle: String, isListed: Bool) async throws {
        try await saveProfile(name: profile?.name ?? "", handle: handle, isListed: isListed, card: myCard)
    }
}

@MainActor
final class FakeAccountService: AccountService {
    let friends: FakeFriendService
    var provider: AccountProvider?
    /// ほかの端末で使っているアカウントの利用者 ID
    var existing: String?
    var confirms = true
    private(set) var isDeleted = false

    init(_ friends: FakeFriendService) { self.friends = friends }

    func link(_ token: SignInToken) async throws {
        if existing != nil { throw AccountError.alreadyUsed }
        provider = .google
    }
    func switchToExisting() async throws {
        friends.me = existing!
        provider = .google
    }
    func signOut() throws { provider = nil }
    func confirm(_ token: SignInToken) async throws { if !confirms { throw AccountError.mismatch } }
    /// サーバーにある、この利用者の箱。`failsAfter` 個消したところで通信が切れる
    var sentCodes: [String] = []
    var failsAfter = Int.max
    func deleteSentBoxes(_ onDelete: (String) throws -> Void) async throws {
        if friends.isOffline { throw DeliveryError.offline }
        for (index, code) in sentCodes.enumerated() {
            if index >= failsAfter { throw DeliveryError.offline }
            try onDelete(code)
        }
        // 登録やログインを先に消すと、箱を消せる人がいなくなる
        hasDeletedBoxes = friends.server.profiles[friends.me] != nil && !isDeleted
    }
    private(set) var hasDeletedBoxes = false
    func deleteUser() async throws { isDeleted = true }
}

@MainActor
struct AccountStoreTests {
    let server = FakeFriendServer()
    let fixture = StoreFixture()
    let token = SignInToken.google(idToken: "id", accessToken: "access")

    private func make(me: String = "phone") -> (AccountStore, FriendStore, FakeAccountService) {
        let service = FakeFriendService(server, me: me), account = FakeAccountService(service)
        let friends = FriendStore(service: service, directory: fixture.directory)
        return (AccountStore(service: account, friends: friends), friends, account)
    }

    /// フレンドはログインした人だけ。前の版でログインせずに登録した人も、ログインすればそのまま使える
    @Test func friendsNeedAnAccount() async throws {
        let (account, friends, _) = make()
        try await friends.join(name: "あおい")
        #expect(account.profile == nil)
        let registered = friends.profile
        try await account.signIn(token)
        #expect(account.profile != nil && account.profile == registered)
    }

    /// 起動の途中など、最初は読めなかったログインに、あとから気付く
    @Test func noticesALoginThatWasNotReadableAtLaunch() async throws {
        let (account, _, service) = make()
        server.profiles["phone"] = Profile(name: "あおい", code: "ABCDEFGH")
        service.provider = .google
        #expect(!account.isSignedIn)
        try await account.restoreIfNeeded()
        #expect(account.isSignedIn && account.profile?.name == "あおい")
    }

    /// 登録を戻せていない端末からでも、サーバーに残さず消す
    @Test func deletingRemovesARegistrationThatWasNeverRestored() async throws {
        let (account, friends, _) = try await reinstalled()
        #expect(friends.profile == nil)
        try await account.delete(confirmedBy: token, boxes: fixture.makeStore())
        #expect(server.profiles.isEmpty && server.codes.isEmpty)
    }

    @Test func signingInKeepsEverything() async throws {
        let (account, friends, _) = make()
        try await friends.join(name: "あおい")
        let before = friends.profile
        try await account.signIn(token)
        #expect(account.isSignedIn)
        #expect(friends.profile == before)
    }

    /// 一度戻し終えたあとで別のアカウントに入り、途中で通信が切れても、次に開いたときに戻す
    @Test func retriesTheRestoreAfterSigningInAgain() async throws {
        let (account, friends, service) = make()
        try await account.signIn(token)
        try await account.restoreIfNeeded()
        try await account.signOut()
        server.profiles["phone"] = Profile(name: "あおい", code: "ABCDEFGH")
        service.friends.isOffline = true
        await #expect(throws: DeliveryError.offline) { try await account.signIn(token) }
        service.friends.isOffline = false
        try await account.restoreIfNeeded()
        #expect(friends.profile?.name == "あおい")
    }

    @Test func anotherPhoneGetsTheProfileBack() async throws {
        let old = FriendStore(service: FakeFriendService(server, me: "account"), directory: StoreFixture().directory)
        try await old.join(name: "あおい")
        try await old.setHandle("aoi_1225", isListed: true)

        let (account, friends, service) = make()
        try await friends.join(name: "かり")
        service.existing = "account"
        try await account.signIn(token)
        // 確認するまでは、何も変えない
        #expect(account.isAskingToSwitch && !account.isSignedIn)
        #expect(friends.profile?.name == "かり")
        try await account.switchToExisting()
        #expect(friends.profile == old.profile)
        // 元の匿名の利用者のコードは残さない
        #expect(server.codes.count == 1)
    }

    /// アプリを消すと登録のファイルは消えるが、ログインは端末に残る
    private func reinstalled() async throws -> (AccountStore, FriendStore, Profile) {
        let (old, before, _) = make()
        try await before.join(name: "あおい")
        try await old.signIn(token)
        try await before.setHandle("aoi_1225", isListed: true)
        let service = FakeFriendService(server, me: "phone"), account = FakeAccountService(service)
        account.provider = .google
        let friends = FriendStore(service: service, directory: StoreFixture().directory)
        return (AccountStore(service: account, friends: friends), friends, before.profile!)
    }

    @Test func reinstallingBringsTheProfileBackAtLaunch() async throws {
        let (account, friends, before) = try await reinstalled()
        #expect(account.isSignedIn && friends.profile == nil)
        try await account.restoreIfNeeded()
        #expect(friends.profile == before)
    }

    @Test func joiningAgainKeepsTheCodeAndID() async throws {
        let (_, friends, before) = try await reinstalled()
        try await friends.join(name: "あおちゃん")
        #expect(friends.profile?.code == before.code && friends.profile?.handle == "aoi_1225")
        #expect(friends.profile?.name == "あおちゃん" && server.profiles["phone"]?.name == "あおちゃん")
        #expect(server.codes.count == 1)
    }

    @Test func signingOutKeepsTheServerSide() async throws {
        let (account, friends, _) = make()
        try await friends.join(name: "あおい")
        try await account.signIn(token)
        try await friends.registerDevice("token")
        await #expect(throws: Never.self) { try await account.signOut() }
        #expect(friends.profile == nil && !account.isSignedIn)
        #expect(server.profiles.count == 1)
        // 次にこの端末を使う人へ、前の人の通知を出さない
        #expect(server.devices["phone"]?.isEmpty == true)
    }

    @Test func canSignOutWithoutAConnection() async throws {
        let (account, friends, service) = make()
        try await friends.join(name: "あおい")
        try await account.signIn(token)
        service.friends.isOffline = true
        try? await friends.registerDevice("token")
        try await account.signOut()
        #expect(friends.profile == nil && !account.isSignedIn)
    }

    @Test func deletingNeedsTheSameAccount() async throws {
        let (account, friends, service) = make()
        try await friends.join(name: "あおい")
        try await account.signIn(token)
        service.confirms = false
        await #expect(throws: AccountError.mismatch) { try await account.delete(confirmedBy: token, boxes: fixture.makeStore()) }
        #expect(server.profiles.count == 1 && !service.isDeleted)
        service.confirms = true
        try await account.delete(confirmedBy: token, boxes: fixture.makeStore())
        #expect(server.profiles.isEmpty && server.codes.isEmpty && service.isDeleted)
        #expect(friends.profile == nil && !account.isSignedIn)
    }

    /// 前の版で登録した内容を、読めずに捨ててしまわない
    @Test func readsRegistrationsFromThePreviousVersion() throws {
        try FileManager.default.createDirectory(at: fixture.directory, withIntermediateDirectories: true)
        let json = #"{"profile":{"name":"あおい","code":"K7QM3XPA"},"friends":[{"id":"b","name":"みなみ"}]}"#
        try Data(json.utf8).write(to: fixture.directory.appending(path: "friends.json"))
        let (_, friends, _) = make()
        #expect(friends.profile == Profile(name: "あおい", code: "K7QM3XPA"))
        #expect(friends.friends.count == 1)
    }

    /// ユーザー ID まで入った、プロフィールを足す前の版
    @Test func readsRegistrationsBeforeProfileCards() throws {
        try FileManager.default.createDirectory(at: fixture.directory, withIntermediateDirectories: true)
        let json = #"{"profile":{"name":"あおい","code":"K7QM3XPA","handle":"aoi_1225","isListed":true},"friends":[{"id":"b","name":"みなみ"}]}"#
        try Data(json.utf8).write(to: fixture.directory.appending(path: "friends.json"))
        let (_, friends, _) = make()
        #expect(friends.profile == Profile(name: "あおい", code: "K7QM3XPA", handle: "aoi_1225", isListed: true))
        #expect(friends.friends.count == 1 && friends.myCard == ProfileCard())
    }

    /// 初めて開いた端末では失うものが無いので、確認せずに前のアカウントへ入る
    @Test func returningOnANewPhoneNeedsNoQuestion() async throws {
        let old = FriendStore(service: FakeFriendService(server, me: "account"), directory: StoreFixture().directory)
        try await old.saveProfile(name: "あおい", handle: "aoi_1225", isListed: true, card: ProfileCard(bio: "やあ"))
        let (account, friends, service) = make()
        service.existing = "account"
        try await account.signIn(token, hasNothingToLose: true)
        #expect(account.isSignedIn && !account.isAskingToSwitch)
        #expect(friends.profile == old.profile && friends.myCard.bio == "やあ")
        // 名前を登録していたら、やはり確認する
        let (busy, named, other) = make()
        try await named.join(name: "かり")
        other.existing = "account"
        try await busy.signIn(token, hasNothingToLose: true)
        #expect(busy.isAskingToSwitch && named.profile?.name == "かり")
    }

    /// 途中で通信が切れても、消えた箱だけが送る前に戻る。前の利用者で送った箱は消せないので、控えを残す
    @Test func onlyForgetsBoxesThatWereDeleted() async throws {
        let (account, friends, service) = make()
        let boxes = StoreFixture().makeStore(delivery: FakeDelivery())
        for title in ["一", "二", "前の利用者"] { try boxes.add(makeBox(title: title), photo: nil) }
        var codes: [String: String] = [:]
        for box in boxes.boxes { codes[box.title] = try await boxes.send(box) }
        func isSent(_ title: String) -> Bool { boxes.boxes.first { $0.title == title }?.shareCode != nil }
        service.sentCodes = [codes["一"]!, codes["二"]!]
        service.failsAfter = 1
        try await friends.join(name: "あおい")
        try await account.signIn(token)
        await #expect(throws: DeliveryError.offline) { try await account.delete(confirmedBy: token, boxes: boxes) }
        #expect(!isSent("一") && isSent("二") && !service.isDeleted)
        service.failsAfter = .max
        try await account.delete(confirmedBy: token, boxes: boxes)
        #expect(!isSent("二") && isSent("前の利用者") && service.isDeleted)
    }

    /// 送っている途中の箱があると、消したあとに届いて残ってしまう
    @Test func waitsForSendingBeforeDeleting() async throws {
        let (account, friends, service) = make()
        let delivery = FakeDelivery(), boxes = StoreFixture().makeStore(delivery: delivery)
        try boxes.add(makeBox(), photo: nil)
        try await friends.join(name: "あおい")
        try await account.signIn(token)
        delivery.isStalled = true
        let sending = Task { try await boxes.send(boxes.boxes[0]) }
        while delivery.sendCount == 0 { await Task.yield() }
        await #expect(throws: DeliveryError.sending) { try await account.delete(confirmedBy: token, boxes: boxes) }
        #expect(!service.isDeleted && friends.profile != nil)
        delivery.isStalled = false
        _ = try await sending.value
    }

    /// 送る途中で「+」が空白に化けて、照合に失敗するのを防ぐ
    @Test func nonceSurvivesFormEncoding() {
        let nonces = (0..<200).map { _ in SignInFlow.makeNonce() }
        #expect(nonces.allSatisfy { $0.count == 64 && $0.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) } })
        #expect(Set(nonces).count == 200)
    }

    /// 送った箱はサーバーから先に消す。端末の箱は残り、送る前の状態に戻る
    @Test func deletingAlsoRemovesSentBoxes() async throws {
        let (account, friends, service) = make()
        let boxes = StoreFixture().makeStore(delivery: FakeDelivery())
        try boxes.add(makeBox(), photo: nil)
        service.sentCodes = [try await boxes.send(boxes.boxes[0])]
        try await friends.join(name: "あおい")
        try await account.signIn(token)
        service.friends.isOffline = true
        await #expect(throws: DeliveryError.offline) { try await account.delete(confirmedBy: token, boxes: boxes) }
        #expect(boxes.boxes[0].shareCode != nil && !service.isDeleted)
        service.friends.isOffline = false
        try await account.delete(confirmedBy: token, boxes: boxes)
        #expect(service.hasDeletedBoxes && service.isDeleted)
        #expect(boxes.boxes.count == 1 && boxes.boxes[0].shareCode == nil)
    }
}

@MainActor
struct SearchTests {
    let server = FakeFriendServer()

    private func store(_ me: String, _ handle: String? = nil, isListed: Bool = true) async throws -> FriendStore {
        let store = FriendStore(service: FakeFriendService(server, me: me), directory: StoreFixture().directory)
        try await store.join(name: me)
        if let handle { try await store.setHandle(handle, isListed: isListed) }
        return store
    }

    @Test func findsByAnyPartOfTheID() async throws {
        let me = try await store("me", "me_minami")
        _ = try await store("a", "minami_1225")
        _ = try await store("b", "love_minami")
        _ = try await store("hidden", "minami_secret", isListed: false)
        _ = try await store("liar", "advertising")
        #expect(try await me.search("@Minami").map(\.handle) == ["love_minami", "minami_1225"])
        #expect(try await me.search("1225").map(\.id) == ["a"])
        let before = server.requests
        #expect(try await me.search("mi").isEmpty)
        #expect(server.requests == before)
    }

    @Test func handlesAreUniqueAndCanBeHidden() async throws {
        let me = try await store("me"), a = try await store("a", "minami_1225")
        await #expect(throws: FriendError.handleTaken) { try await me.setHandle("Minami_1225", isListed: true) }
        #expect(me.profile?.handle == nil)
        try await a.setHandle("", isListed: false)
        #expect(try await me.search("minami").isEmpty)
    }

    @Test func nobodyBecomesAFriendWithoutApproval() async throws {
        let a = try await store("a", "aoi_1225"), b = try await store("b", "minami")
        let found = try #require(try await a.search("minami").first)
        try await a.request(found)
        #expect(a.sentRequests.map(\.id) == ["b"])
        #expect(a.friends.isEmpty)
        try await b.refresh()
        #expect(b.requests.map(\.id) == ["a"])
        #expect(b.friends.isEmpty)
        try await b.approve(b.requests[0])
        #expect(b.requests.isEmpty && b.friends.map(\.id) == ["a"])
        try await a.refresh()
        #expect(a.friends.map(\.id) == ["b"] && a.sentRequests.isEmpty)
    }

    @Test func requestsCanBeDeclinedOrCancelled() async throws {
        let a = try await store("a", "aoi_1225"), b = try await store("b", "minami")
        let found = try #require(try await a.search("minami").first)
        try await a.request(found)
        try await b.refresh()
        try await b.decline(b.requests[0])
        #expect(b.requests.isEmpty && b.friends.isEmpty)
        try await a.request(found)
        try await a.cancelRequest(to: a.sentRequests[0])
        try await b.refresh()
        #expect(b.requests.isEmpty)
    }

    /// 申請したあとにコードで追加したら、申請は片付ける
    @Test func requestsDisappearOnceFriends() async throws {
        let a = try await store("a", "aoi_1225"), b = try await store("b", "minami")
        try await a.request(#require(try await a.search("minami").first))
        try await b.add(code: #require(a.profile?.code))
        try await b.refresh()
        try await a.refresh()
        #expect(b.requests.isEmpty && a.sentRequests.isEmpty)
        #expect(server.asks["b"]?.isEmpty == true)
    }

    @Test(arguments: [("@Minami_1225", "minami_1225"), ("abcd", "abcd"), ("a23456789012345", "a23456789012345"), ("mina.mi_12", "mina.mi_12")])
    func acceptsUserIDs(input: String, id: String) { #expect(UserID.normalize(input) == id) }

    @Test(arguments: ["abc", "a234567890123456", "1minami", "_minami", "mi-nami", "みなみです", "mi nami", "", ".minami", "minami.", "mina..mi"])
    func rejectsUserIDs(input: String) { #expect(UserID.normalize(input) == nil) }

    @Test func indexesEveryPart() {
        #expect(UserID.grams("a.bc") == ["a.b", "a.bc", ".bc"].sorted())
        #expect(UserID.grams("abcde") == ["abc", "abcd", "abcde", "bcd", "bcde", "cde"])
        // サーバーのルールの上限（120）に収まる
        #expect(UserID.grams("abcdefghijklmno").count == 91)
    }
}
