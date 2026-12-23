import Foundation
import Observation
import OSLog

/// 自分の名前とコード、フレンドの一覧。登録するまでは、サーバーと通信しない
@MainActor
@Observable
final class FriendStore {
    static let nameLimit = 20

    /// 端末に残す内容
    private struct Saved: Codable {
        var profile: Profile?
        /// 登録を始めたコード。返事が途切れても、やり直しで別のコードを増やさないように残す
        var pendingCode: String?
        var friends: [Friend] = []
    }

    private var saved = Saved()
    var profile: Profile? { saved.profile }
    var friends: [Friend] { saved.friends }
    /// 届いた申請と、承認を待っている申請
    private(set) var requests: [Friend] = []
    private(set) var sentRequests: [Friend] = []
    private var blockedIDs: Set<String> = []
    /// 自分の写真とひとこと
    var myCard: ProfileCard { savedCards.mine }
    /// 会った人の写真とひとこと。端末に残すのは、フレンドの分だけ
    private(set) var cards: [String: ProfileCard] = [:]

    private struct SavedCards: Codable {
        var mine = ProfileCard()
        var friends: [String: ProfileCard] = [:]
    }
    private var savedCards = SavedCards()

    @ObservationIgnored private let service: (any FriendService)?
    /// 登録を失うとコードも相手も失うので、書き終わりを待てるファイルに置く
    @ObservationIgnored private let file: JSONFile<Saved>
    /// 写真は、失っても取り直せるので分けて置く
    @ObservationIgnored private let cardFile: JSONFile<SavedCards>
    /// 読めるまでは保存しない。空の内容で上書きすると、コードもフレンドも失う
    @ObservationIgnored private var isLoaded = false
    @ObservationIgnored private let logger = Logger(subsystem: "com.mn329.okuribako", category: "friends")
    @ObservationIgnored private var deviceToken: String?
    @ObservationIgnored private var isDeviceRegistered = false
    @ObservationIgnored private var isCollecting = false

    init(service: (any FriendService)?, directory: URL) {
        self.service = service
        file = JSONFile(url: directory.appending(path: "friends.json"))
        cardFile = JSONFile(url: directory.appending(path: "cards.json"))
        do { try loadIfNeeded() } catch { logger.error("登録をまだ読めません: \(error)") }
    }

    /// ロック中に起こされたときなど、起動時に読めなかった内容を読み直す
    func loadIfNeeded() throws {
        guard !isLoaded else { return }
        let saved = try file.load() ?? Saved(), savedCards = try cardFile.load() ?? SavedCards()
        self.saved = saved
        self.savedCards = savedCards
        cards = savedCards.friends
        isLoaded = true
    }

    var isAvailable: Bool { service != nil }

    func join(name: String) async throws {
        let service = try available(), name = try valid(name)
        // 前の登録がサーバーに残っていれば引き継ぐ。新しく作ると、コードとユーザー ID を失う
        if let existing = try await service.profile() {
            try save {
                $0.profile = existing
                $0.pendingCode = nil
            }
            try await refresh()
            return try await rename(to: name)
        }
        while true {
            let code = saved.pendingCode ?? ShareCode.generate()
            try save { $0.pendingCode = code }
            let profile = Profile(name: name, code: code)
            do {
                try await service.publish(profile)
            } catch DeliveryError.codeTaken {
                try save { $0.pendingCode = nil }
                continue
            }
            try save {
                $0.profile = profile
                $0.pendingCode = nil
            }
            return
        }
    }

    func rename(to name: String) async throws {
        let name = try valid(name)
        try await publish { $0.name = name }
        try await available().rename(to: name, for: friends)
    }

    /// プロフィールの画面の内容をまとめて保存する。登録がまだなら、ここで登録する
    /// - Parameter handle: 空なら、ユーザー ID は今のまま
    func saveProfile(name: String, handle input: String, isListed: Bool, card: ProfileCard) async throws {
        let service = try available(), name = try valid(name)
        // 途中まで保存されないように、形は先に確かめる
        let handle = UserID.normalize(input)
        guard handle != nil || UserID.query(input).isEmpty else { throw FriendError.invalidHandle }
        guard (card.bio ?? "").unicodeScalars.count <= ProfileCard.bioLimit else { throw FriendError.invalidBio }
        guard !ContentFilter.isOffensive(card.bio ?? ""), !ContentFilter.isOffensive(handle ?? "") else { throw FriendError.offensive }
        if profile == nil { try await join(name: name) }
        let isRenamed = profile?.name != name
        try await publish {
            $0.name = name
            if let handle { $0.handle = handle }
            if $0.handle != nil { $0.isListed = isListed }
        }
        if isRenamed {
            // 追加してくれたばかりの人にも、新しい名前が届くように
            try await refresh()
            try await service.rename(to: name, for: friends)
        }
        guard card != myCard else { return }
        try await service.publish(card)
        try saveCards { $0.mine = card }
    }

    /// 写真とひとことを取りに行く。飾りなので、取れなくても知らせない
    func loadCards(for ids: [String]) async {
        guard let service, !ids.isEmpty, let loaded = try? await service.cards(of: ids) else { return }
        for id in ids { cards[id] = loaded[id] }
        let known = Set(friends.map(\.id))
        try? saveCards { $0.friends = cards.filter { known.contains($0.key) } }
    }

    private func publish(_ change: (inout Profile) -> Void) async throws {
        guard let old = profile else { throw DeliveryError.unavailable }
        var new = old
        change(&new)
        guard new != old else { return }
        try await available().publish(new)
        try stillSignedIn(as: old.code)
        try save { $0.profile = new }
    }

    /// ログインしたあとに、サーバーの内容に合わせる
    func restore() async throws {
        let service = try available()
        if let remote = try await service.profile() {
            let card = try? await service.myCard()
            try save { $0.profile = remote }
            if let card { try saveCards { $0.mine = card } }
            try await refresh()
        } else if let profile {
            // 設定をサーバーに置く前の版で登録した人
            try await service.publish(profile)
        }
    }

    /// 端末に残した内容だけを消す
    func forget() throws {
        try save { $0 = Saved() }
        try saveCards { $0 = SavedCards() }
        cards = [:]
        isDeviceRegistered = false
        requests = []
        sentRequests = []
        blockedIDs = []
    }

    /// だれのコードかを調べる。まだ追加はしない
    func find(code: String) async throws -> Friend {
        guard let profile else { throw DeliveryError.unavailable }
        guard code != profile.code else { throw FriendError.isSelf }
        return try await available().lookup(code: code)
    }

    @discardableResult
    func add(code: String) async throws -> Friend {
        let service = try available()
        guard let profile else { throw DeliveryError.unavailable }
        let friend = try await find(code: code)
        try await service.add(friend, code: code, myName: profile.name)
        try setFriends(friends.filter { $0.id != friend.id } + [friend])
        return friend
    }

    func remove(_ friend: Friend) async throws {
        try await available().remove(friend)
        blockedIDs.insert(friend.id)
        try setFriends(friends.filter { $0.id != friend.id })
    }

    func isBlocked(_ id: String) -> Bool { blockedIDs.contains(id) }

    func block(_ person: Friend) async throws {
        try await available().block(person)
        blockedIDs.insert(person.id)
        requests.removeAll { $0.id == person.id }
        sentRequests.removeAll { $0.id == person.id }
        try setFriends(friends.filter { $0.id != person.id })
    }

    /// 運営に知らせて、つながりも切る
    func report(_ person: Friend, reason: ReportReason) async throws {
        try await available().report(.person(id: person.id), reason: reason)
        try await block(person)
    }

    /// 相手が追加してくれた分も含めて、一覧を取り直す
    func refresh() async throws {
        try loadIfNeeded()
        guard let code = profile?.code else { return }
        let service = try available()
        let current = try await service.friends()
        try stillSignedIn(as: code)
        try setFriends(current)
        // コードでの追加など、別の道でフレンドになっていたら、残った申請を片付ける
        let ids = Set(current.map(\.id))
        var incoming: [Friend] = [], outgoing: [Friend] = []
        for request in try await service.requests() {
            if ids.contains(request.id) { try? await service.decline(request) } else { incoming.append(request) }
        }
        for request in try await service.sentRequests() {
            if ids.contains(request.id) { try? await service.cancelRequest(to: request) } else { outgoing.append(request) }
        }
        try stillSignedIn(as: code)
        let blocked = Set(try await service.blocked().map(\.id))
        try stillSignedIn(as: code)
        blockedIDs = blocked
        requests = incoming
        sentRequests = outgoing
    }

    /// この端末に通知が届くようにする。登録できていれば、何もしない
    func registerDevice(_ token: String) async throws {
        guard profile != nil, let service, !isDeviceRegistered || deviceToken != token else { return }
        deviceToken = token
        isDeviceRegistered = false
        try await service.addDevice(token)
        isDeviceRegistered = true
    }

    /// ログアウトする前に呼ぶ。通信できなくても、ログアウトは止めない
    func unregisterDevice() async {
        guard let deviceToken, let service else { return }
        isDeviceRegistered = false
        try? await service.removeDevice(deviceToken)
    }

    func leave() async throws {
        guard let profile else { return }
        try await available().leave(profile)
        try forget()
    }

    // MARK: - 検索と申請

    /// ID の一部で探す。短すぎるときは何も返さない
    func search(_ input: String) async throws -> [FoundUser] {
        let query = UserID.query(input)
        guard query.count >= UserID.minimumQuery else { return [] }
        // 名簿の索引は本人が書くので、本当に含まれているかを確かめる
        return try await available().search(query).filter { $0.handle.contains(query) }.sorted { $0.handle < $1.handle }
    }

    func request(_ user: FoundUser) async throws {
        guard let profile else { throw DeliveryError.unavailable }
        let friend = Friend(id: user.id, name: user.name)
        try await available().request(friend, myName: profile.name)
        sentRequests = sentRequests.filter { $0.id != friend.id } + [friend]
        // 自分が外していた相手なら、その場でフレンドに戻ることがある
        try? await refresh()
    }

    func cancelRequest(to friend: Friend) async throws {
        try await available().cancelRequest(to: friend)
        sentRequests.removeAll { $0.id == friend.id }
    }

    func approve(_ friend: Friend) async throws {
        guard let profile else { throw DeliveryError.unavailable }
        try await available().approve(friend, myName: profile.name)
        requests.removeAll { $0.id == friend.id }
        try setFriends(friends.filter { $0.id != friend.id } + [friend])
    }

    func decline(_ friend: Friend) async throws {
        try await available().decline(friend)
        requests.removeAll { $0.id == friend.id }
    }

    // MARK: - 箱

    /// 箱を送り、相手の「とどいた」に出す
    func deliver(_ box: Box, to friend: Friend, from boxes: BoxStore) async throws {
        let service = try available()
        let code = try await boxes.send(box)
        try await service.notify(friend, boxCode: code)
        try boxes.markDelivered(box, to: friend.id)
    }

    /// フレンドから届いた箱を取り込み、送り主の名前を返す
    func collect(into boxes: BoxStore) async throws -> [String] {
        try loadIfNeeded()
        try boxes.loadIfNeeded()
        guard profile != nil, let service, !isCollecting else { return [] }
        isCollecting = true
        defer { isCollecting = false }
        let items = try await service.inbox()
        // 申請が届くのは、ユーザー ID を決めた人だけ
        guard !items.isEmpty || profile?.handle != nil else { return [] }
        try await refresh()
        var senders: [String] = []
        for item in items {
            // 外した相手から届いていた分は、受け取らずに消す
            if let friend = friends.first(where: { $0.id == item.from }) {
                do {
                    if case .added = try await boxes.receive(code: item.code, from: friend.name) { senders.append(friend.name) }
                } catch DeliveryError.notFound {
                    // 送り主がもう箱を消した
                } catch {
                    // 通信できなければ残しておき、次に開いたときにやり直す
                    continue
                }
            }
            try? await service.clear(item)
        }
        return senders
    }

    // MARK: -

    private func available() throws -> any FriendService {
        try loadIfNeeded()
        guard let service else { throw DeliveryError.unavailable }
        return service
    }

    /// 通信しているあいだにログアウトしたら、前の人の内容を書き戻さない
    private func stillSignedIn(as code: String) throws {
        guard profile?.code == code else { throw CancellationError() }
    }

    private func valid(_ name: String) throws -> String {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        // サーバーのルールと同じ数え方にする
        guard !name.isEmpty, name.unicodeScalars.count <= Self.nameLimit else { throw FriendError.invalidName }
        guard !ContentFilter.isOffensive(name) else { throw FriendError.offensive }
        return name
    }

    private func setFriends(_ friends: [Friend]) throws {
        try save { $0.friends = friends.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } }
    }

    private func saveCards(_ change: (inout SavedCards) -> Void) throws {
        try loadIfNeeded()
        var updated = savedCards
        change(&updated)
        try cardFile.save(updated)
        savedCards = updated
    }

    /// 保存できたときだけ画面の状態を変える
    private func save(_ change: (inout Saved) -> Void) throws {
        try loadIfNeeded()
        var updated = saved
        change(&updated)
        try file.save(updated)
        saved = updated
    }
}
