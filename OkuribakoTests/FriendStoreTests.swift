import Foundation
import Testing
@testable import Okuribako

/// サーバーの代わり。`me` を変えると別の利用者になる
@MainActor
final class FakeFriendServer {
    var codes: [String: Friend] = [:]
    var lists: [String: [String: (name: String, blocked: Bool)]] = [:]
    var inboxes: [String: [InboxItem]] = [:]
    var profiles: [String: Profile] = [:]
    var cards: [String: ProfileCard] = [:]
    /// [届け先: [申請した人: 名前]]
    var asks: [String: [String: String]] = [:]
    /// [利用者: 通知の宛先]
    var devices: [String: Set<String>] = [:]
    var requests = 0
    var reports: [ReportTarget] = []
}

@MainActor
final class FakeFriendService: FriendService {
    let server: FakeFriendServer
    var me: String
    var losesReply = false
    var isOffline = false
    var whileLoadingFriends: (() throws -> Void)?

    init(_ server: FakeFriendServer, me: String) {
        self.server = server
        self.me = me
    }

    func publish(_ profile: Profile) async throws {
        server.requests += 1
        if let owner = server.codes[profile.code]?.id, owner != me { throw DeliveryError.codeTaken }
        if let handle = profile.handle, server.profiles.contains(where: { $0.key != me && $0.value.handle == handle }) { throw FriendError.handleTaken }
        server.codes[profile.code] = Friend(id: me, name: profile.name)
        server.profiles[me] = profile
        if losesReply { throw DeliveryError.offline }
    }
    func profile() async throws -> Profile? {
        if isOffline { throw DeliveryError.offline }
        return server.profiles[me]
    }
    func addDevice(_ token: String) async throws {
        if isOffline { throw DeliveryError.offline }
        server.requests += 1
        server.devices[me, default: []].insert(token)
    }
    func removeDevice(_ token: String) async throws {
        if isOffline { throw DeliveryError.offline }
        server.devices[me]?.remove(token)
    }
    func publish(_ card: ProfileCard) async throws { server.cards[me] = card }
    func cards(of ids: [String]) async throws -> [String: ProfileCard] { server.cards.filter { ids.contains($0.key) } }
    func myCard() async throws -> ProfileCard { server.cards[me] ?? ProfileCard() }
    func search(_ query: String) async throws -> [FoundUser] {
        server.requests += 1
        // 索引を偽って、関係ない検索にも出てくる人がいる
        return server.profiles.filter { $0.key != me && $0.value.isListed == true && ($0.value.handle!.contains(query) || $0.key == "liar") }
            .map { FoundUser(id: $0.key, handle: $0.value.handle!, name: $0.value.name) }
    }
    func request(_ friend: Friend, myName: String) async throws {
        if server.lists[friend.id]?[me] != nil { throw FriendError.refused }
        server.asks[friend.id, default: [:]][me] = myName
    }
    func requests() async throws -> [Friend] { (server.asks[me] ?? [:]).map { Friend(id: $0.key, name: $0.value) } }
    func sentRequests() async throws -> [Friend] {
        server.asks.filter { $0.value[me] != nil }.map { Friend(id: $0.key, name: server.profiles[$0.key]?.name ?? "?") }
    }
    func approve(_ friend: Friend, myName: String) async throws {
        guard server.asks[me]?.removeValue(forKey: friend.id) != nil else { throw FriendError.refused }
        server.lists[friend.id, default: [:]][me] = (myName, false)
        server.lists[me, default: [:]][friend.id] = (friend.name, false)
    }
    func decline(_ friend: Friend) async throws { server.asks[me]?[friend.id] = nil }
    func cancelRequest(to friend: Friend) async throws { server.asks[friend.id]?[me] = nil }
    func rename(to name: String, for friends: [Friend]) async throws {
        for friend in friends { server.lists[friend.id]?[me]?.name = name }
    }
    func lookup(code: String) async throws -> Friend {
        guard let friend = server.codes[code] else { throw FriendError.notFound }
        return friend
    }
    func add(_ friend: Friend, code: String, myName: String) async throws {
        if server.lists[friend.id]?[me]?.blocked == true { throw FriendError.refused }
        server.lists[friend.id, default: [:]][me] = (myName, false)
        server.lists[me, default: [:]][friend.id] = (friend.name, false)
    }
    func remove(_ friend: Friend) async throws { server.lists[me]?[friend.id]?.blocked = true }
    func block(_ friend: Friend) async throws {
        server.asks[me]?[friend.id] = nil
        server.asks[friend.id]?[me] = nil
        server.lists[me, default: [:]][friend.id] = (friend.name, true)
    }
    func blocked() async throws -> [Friend] {
        (server.lists[me] ?? [:]).filter { $0.value.blocked }.map { Friend(id: $0.key, name: $0.value.name) }
    }
    func report(_ target: ReportTarget, reason: ReportReason) async throws {
        if isOffline { throw DeliveryError.offline }
        server.reports.append(target)
    }
    func friends() async throws -> [Friend] {
        try whileLoadingFriends?()
        return (server.lists[me] ?? [:]).filter { !$0.value.blocked }.map { Friend(id: $0.key, name: $0.value.name) }
    }
    func notify(_ friend: Friend, boxCode: String) async throws {
        guard server.lists[friend.id]?[me]?.blocked == false else { throw FriendError.refused }
        server.inboxes[friend.id, default: []].append(InboxItem(code: boxCode, from: me))
    }
    func inbox() async throws -> [InboxItem] {
        server.requests += 1
        return server.inboxes[me] ?? []
    }
    func clear(_ item: InboxItem) async throws { server.inboxes[me]?.removeAll { $0 == item } }
    func leave(_ profile: Profile) async throws {
        server.codes[profile.code] = nil
        server.profiles[me] = nil
        server.cards[me] = nil
        server.devices[me] = nil
        server.lists[me] = nil
    }
}

@MainActor
struct FriendStoreTests {
    let server = FakeFriendServer()
    let delivery = FakeDelivery()
    let mine = StoreFixture(), theirs = StoreFixture()

    private func store(_ fixture: StoreFixture, me: String) -> FriendStore {
        FriendStore(service: FakeFriendService(server, me: me), directory: fixture.directory)
    }

    private func pair() async throws -> (a: FriendStore, b: FriendStore) {
        let a = store(mine, me: "a"), b = store(theirs, me: "b")
        try await a.join(name: "あおい")
        try await b.join(name: " みなみ ")
        try await a.add(code: #require(b.profile?.code))
        return (a, b)
    }

    @Test func addingOnceMakesBothFriends() async throws {
        let (a, b) = try await pair()
        #expect(a.friends == [Friend(id: "b", name: "みなみ")])
        try await b.refresh()
        #expect(b.friends == [Friend(id: "a", name: "あおい")])
        // 次に起動しても残っている
        let relaunched = store(mine, me: "a")
        #expect(relaunched.friends == a.friends)
        #expect(relaunched.profile == a.profile)
        // 直後に電源が切れても失わないよう、書き終えたファイルがある
        #expect(FileManager.default.fileExists(atPath: mine.directory.appending(path: "friends.json").path))
    }

    @Test func aBoxReachesTheFriendOnce() async throws {
        let (a, b) = try await pair()
        let sent = mine.makeStore(delivery: delivery), received = theirs.makeStore(delivery: delivery)
        try sent.add(makeBox(title: "贈り物"), photo: nil)
        try await a.deliver(sent.boxes[0], to: a.friends[0], from: sent)
        #expect(sent.boxes[0].deliveredTo == ["b"])

        #expect(try await b.collect(into: received) == ["あおい"])
        #expect(received.boxes.map(\.title) == ["贈り物"])
        #expect(received.boxes[0].senderName == "あおい")
        #expect(try await b.collect(into: received).isEmpty)
        #expect(received.boxes.count == 1)
    }

    /// 消された箱が混ざっていても、ほかの箱は届く。通信できないときは残しておく
    @Test func badItemsDoNotBlockTheOthers() async throws {
        let (a, b) = try await pair()
        let sent = mine.makeStore(delivery: delivery), received = theirs.makeStore(delivery: delivery)
        for title in ["消す箱", "残る箱"] {
            try sent.add(makeBox(title: title), photo: nil)
            try await a.deliver(sent.boxes.last!, to: a.friends[0], from: sent)
        }
        try await sent.delete(sent.boxes[0])
        delivery.failure = .offline
        #expect(try await b.collect(into: received).isEmpty)
        #expect(server.inboxes["b"]?.count == 2)
        delivery.failure = nil
        #expect(try await b.collect(into: received) == ["あおい"])
        #expect(received.boxes.map(\.title) == ["残る箱"])
        #expect(server.inboxes["b"]?.isEmpty == true)
    }

    @Test func removedFriendsCannotSendOrComeBack() async throws {
        let (a, b) = try await pair()
        let sent = mine.makeStore(delivery: delivery), received = theirs.makeStore(delivery: delivery)
        try sent.add(makeBox(), photo: nil)
        try await a.deliver(sent.boxes[0], to: a.friends[0], from: sent)
        try await b.refresh()
        try await b.remove(b.friends[0])
        #expect(b.friends.isEmpty)
        // 外す前に届いていた分も受け取らない
        #expect(try await b.collect(into: received).isEmpty)
        #expect(received.boxes.isEmpty)
        await #expect(throws: FriendError.refused) { try await a.deliver(sent.boxes[0], to: a.friends[0], from: sent) }
        // 箱は送れているので、コードでは渡せる
        #expect(sent.boxes[0].shareCode != nil)
        await #expect(throws: FriendError.refused) { try await a.add(code: #require(b.profile?.code)) }
    }

    /// 使わない人の端末からは、何も送らない
    // MARK: - プロフィール

    @Test func savesTheWholeProfileAtOnce() async throws {
        let a = store(mine, me: "a"), card = ProfileCard(bio: "よろしくね", icon: Data("icon".utf8))
        try await a.saveProfile(name: "あおい", handle: "@Aoi_1225", isListed: true, card: card)
        #expect(a.profile?.name == "あおい" && a.profile?.handle == "aoi_1225" && a.profile?.isListed == true)
        #expect(a.myCard == card && server.cards["a"] == card)
        // ID を決めなくても保存でき、前に決めた ID は消えない
        try await a.saveProfile(name: "あおちゃん", handle: "", isListed: true, card: ProfileCard())
        #expect(a.profile?.name == "あおちゃん" && a.profile?.handle == "aoi_1225")
        #expect(server.cards["a"] == ProfileCard())
    }

    @Test func badProfilesAreRejectedBeforeAnythingIsSent() async throws {
        let a = store(mine, me: "a")
        await #expect(throws: FriendError.invalidHandle) { try await a.saveProfile(name: "あおい", handle: "あ", isListed: false, card: ProfileCard()) }
        await #expect(throws: FriendError.invalidBio) {
            try await a.saveProfile(name: "あおい", handle: "", isListed: false, card: ProfileCard(bio: String(repeating: "あ", count: 61)))
        }
        #expect(server.requests == 0 && a.profile == nil)
    }

    @Test func renamingInTheProfileReachesFriends() async throws {
        let (a, b) = try await pair()
        try await b.saveProfile(name: "みなちゃん", handle: "", isListed: false, card: ProfileCard())
        try await a.refresh()
        #expect(a.friends.first?.name == "みなちゃん")
    }

    @Test func remembersFriendsCardsAndForgetsStrangers() async throws {
        let (a, b) = try await pair()
        let card = ProfileCard(bio: "旅が好き", icon: Data("b".utf8))
        try await b.saveProfile(name: "みなみ", handle: "", isListed: false, card: card)
        server.cards["stranger"] = ProfileCard(bio: "だれか")
        await a.loadCards(for: ["b", "stranger"])
        #expect(a.cards["b"] == card && a.cards["stranger"]?.bio == "だれか")
        // 次に開いたときは、通信する前からフレンドの分だけ見える
        let reopened = store(mine, me: "a")
        #expect(reopened.cards == ["b": card])
        // 相手が写真を消したら、こちらでも消える
        try await b.saveProfile(name: "みなみ", handle: "", isListed: false, card: ProfileCard())
        await a.loadCards(for: ["b"])
        #expect(a.cards["b"] == ProfileCard())
        try a.forget()
        #expect(a.cards.isEmpty && store(mine, me: "a").cards.isEmpty)
    }

    // MARK: - 通知の宛先

    @Test func registersTheDeviceOnceAfterJoining() async throws {
        let a = store(mine, me: "a")
        try await a.registerDevice("token")
        #expect(server.devices.isEmpty, "登録するまでは、届くものが無い")
        try await a.join(name: "あおい")
        try await a.registerDevice("token")
        let requests = server.requests
        try await a.registerDevice("token")
        #expect(server.devices["a"] == ["token"] && server.requests == requests)
        // 宛先が変わったら登録し直す
        try await a.registerDevice("new")
        #expect(server.devices["a"]?.contains("new") == true)
    }

    @Test func rejoiningRegistersTheDeviceAgain() async throws {
        let a = store(mine, me: "a")
        try await a.join(name: "あおい")
        try await a.registerDevice("token")
        try await a.leave()
        #expect(server.devices["a"] == nil)
        try await a.join(name: "あおい")
        try await a.registerDevice("token")
        #expect(server.devices["a"] == ["token"])
    }

    /// 読めないファイルを上書きすると、コードとフレンドを取り戻せなくなる
    @Test func setsAsideRegistrationsItCannotRead() async throws {
        let broken = Data("{壊れた".utf8)
        try FileManager.default.createDirectory(at: mine.directory, withIntermediateDirectories: true)
        try broken.write(to: mine.directory.appending(path: "friends.json"))
        let a = store(mine, me: "a")
        #expect(a.profile == nil)
        try await a.join(name: "あおい")
        let kept = try FileManager.default.contentsOfDirectory(at: mine.directory, includingPropertiesForKeys: nil).filter { $0.lastPathComponent.hasPrefix("friends-unreadable") }
        #expect(kept.count == 1)
        #expect(try Data(contentsOf: try #require(kept.first)) == broken)
    }

    /// ロック中などで読めないだけなら、動かさず、上書きもしない
    @Test(arguments: ["friends.json", "cards.json"]) func lockedFilesAreNeitherMovedNorOverwritten(name: String) async throws {
        let card = ProfileCard(bio: "ひとこと", icon: nil)
        try await store(mine, me: "a").saveProfile(name: "あおい", handle: "", isListed: false, card: card)
        let file = mine.directory.appending(path: name), before = try Data(contentsOf: file)
        try mine.setLocked(true, file)
        let a = store(mine, me: "a")
        await #expect(throws: (any Error).self) { try await a.saveProfile(name: "べつの名前", handle: "", isListed: false, card: ProfileCard()) }
        try mine.setLocked(false, file)
        #expect(try Data(contentsOf: file) == before)
        // 読めるようになったら、元に戻る
        try await a.refresh()
        #expect(a.profile?.name == "あおい")
        #expect(a.myCard == card)
    }

    /// 取りに行っているあいだにログアウトしたら、前の人のフレンドを書き戻さない
    @Test func signingOutDuringARefreshStaysSignedOut() async throws {
        let (_, b) = try await pair()
        let service = FakeFriendService(server, me: "a"), a = FriendStore(service: service, directory: mine.directory)
        #expect(!a.friends.isEmpty)
        service.whileLoadingFriends = { try a.forget() }
        try? await a.refresh()
        #expect(a.friends.isEmpty)
        #expect(store(mine, me: "a").friends.isEmpty)
        #expect(b.profile != nil)
    }

    @Test func staysQuietUntilJoined() async throws {
        let a = store(mine, me: "a")
        #expect(try await a.collect(into: mine.makeStore(delivery: delivery)).isEmpty)
        try await a.refresh()
        #expect(server.requests == 0)
    }

    @Test func retryingKeepsTheSameCode() async throws {
        let service = FakeFriendService(server, me: "a")
        service.losesReply = true
        let a = FriendStore(service: service, directory: mine.directory)
        await #expect(throws: DeliveryError.offline) { try await a.join(name: "あおい") }
        #expect(a.profile == nil)
        service.losesReply = false
        try await a.join(name: "あおい")
        #expect(server.codes.count == 1)
    }

    @Test func renamesEverywhereAndLeaves() async throws {
        let (a, b) = try await pair()
        try await a.rename(to: "あおちゃん")
        try await b.refresh()
        #expect(b.friends.map(\.name) == ["あおちゃん"])
        try await a.leave()
        #expect(a.profile == nil && a.friends.isEmpty)
        #expect(store(mine, me: "a").profile == nil)
        #expect(server.codes.count == 1)
    }

    @Test func rejectsBadInput() async throws {
        let (a, _) = try await pair()
        await #expect(throws: FriendError.isSelf) { try await a.add(code: #require(a.profile?.code)) }
        await #expect(throws: FriendError.notFound) { try await a.add(code: "ZZZZZZZZ") }
        await #expect(throws: FriendError.invalidName) { try await a.rename(to: "  ") }
        await #expect(throws: FriendError.invalidName) { try await a.rename(to: String(repeating: "あ", count: 21)) }
    }

    @Test func friendLinksAreNotBoxLinks() throws {
        let url = ShareCode.friendLink(for: "K7QM3XPA")
        #expect(ShareCode.friendCode(from: url) == "K7QM3XPA")
        #expect(ShareCode.code(from: url) == nil)
        #expect(ShareCode.friendCode(from: ShareCode.link(for: "K7QM3XPA")) == nil)
    }

    /// 断るだけだと何度でも申請できるので、ブロックで止める
    @Test func blockingStopsFurtherRequests() async throws {
        let a = store(mine, me: "a"), b = store(theirs, me: "b")
        try await a.join(name: "あおい")
        try await b.join(name: "みなみ")
        try await b.request(FoundUser(id: "a", handle: "aoi_1225", name: "あおい"))
        try await a.refresh()
        let person = try #require(a.requests.first)
        try await a.block(person)
        #expect(a.requests.isEmpty && a.isBlocked("b"))
        try await a.refresh()
        #expect(a.isBlocked("b") && !a.isBlocked("c"))
        await #expect(throws: FriendError.refused) { try await b.request(FoundUser(id: "a", handle: "aoi_1225", name: "あおい")) }
    }

    /// 通報したら、その人とのつながりも切る
    @Test func reportingAFriendAlsoBlocksThem() async throws {
        let (a, _) = try await pair()
        let friend = try #require(a.friends.first)
        try await a.report(friend, reason: .harassment)
        #expect(server.reports == [.person(id: friend.id)])
        #expect(a.friends.isEmpty && server.lists["a"]?[friend.id]?.blocked == true)
    }

    /// だれでも見られるプロフィールには、ひどい言葉を載せられない
    @Test func refusesOffensiveProfiles() async throws {
        let a = store(mine, me: "a")
        await #expect(throws: FriendError.offensive) { try await a.join(name: "死ね") }
        await #expect(throws: FriendError.offensive) {
            try await a.saveProfile(name: "あおい", handle: "", isListed: true, card: ProfileCard(bio: "みんな ころす"))
        }
        await #expect(throws: FriendError.offensive) { try await a.saveProfile(name: "あおい", handle: "Fuck_you", isListed: true, card: ProfileCard()) }
        #expect(a.profile == nil)
        // 似ているだけの言葉は通す
        try await a.saveProfile(name: "パチンコ好き", handle: "grape_12", isListed: true, card: ProfileCard(bio: "こころすこやかにロマンコミック"))
    }

    /// 読み取っただけでは追加せず、相手の名前を確かめられる
    @Test func findsWhoseCodeItIsWithoutAdding() async throws {
        let a = store(mine, me: "a"), b = store(theirs, me: "b")
        try await a.join(name: "あおい")
        try await b.join(name: "みなみ")
        #expect(try await a.find(code: #require(b.profile?.code)).name == "みなみ")
        #expect(a.friends.isEmpty)
        await #expect(throws: FriendError.isSelf) { try await a.find(code: #require(a.profile?.code)) }
    }
}
