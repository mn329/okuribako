import Foundation
import Observation

/// 自分の名前とコード、フレンドの一覧。登録するまでは、サーバーと通信しない
@MainActor
@Observable
final class FriendStore {
    struct Profile: Codable, Equatable {
        var name: String
        var code: String
    }

    static let nameLimit = 20

    /// 端末に残す内容
    private struct Saved: Codable {
        var profile: Profile?
        /// 登録を始めたコード。返事が途切れても、やり直しで別のコードを増やさないように残す
        var pendingCode: String?
        var friends: [Friend] = []
    }

    private var saved: Saved
    var profile: Profile? { saved.profile }
    var friends: [Friend] { saved.friends }

    @ObservationIgnored private let service: (any FriendService)?
    /// 登録を失うとコードも相手も失うので、書き終わりを待てるファイルに置く
    @ObservationIgnored private let file: URL
    @ObservationIgnored private var isCollecting = false

    init(service: (any FriendService)?, directory: URL) {
        self.service = service
        file = directory.appending(path: "friends.json")
        saved = (try? JSONDecoder().decode(Saved.self, from: Data(contentsOf: file))) ?? Saved()
    }

    var isAvailable: Bool { service != nil }

    func join(name: String) async throws {
        let service = try available(), name = try valid(name)
        while true {
            let code = saved.pendingCode ?? ShareCode.generate()
            try save { $0.pendingCode = code }
            do {
                try await service.register(name: name, code: code)
            } catch DeliveryError.codeTaken {
                try save { $0.pendingCode = nil }
                continue
            }
            try save {
                $0.profile = Profile(name: name, code: code)
                $0.pendingCode = nil
            }
            return
        }
    }

    func rename(to name: String) async throws {
        guard let profile else { return }
        let service = try available(), name = try valid(name)
        try await service.register(name: name, code: profile.code)
        try save { $0.profile?.name = name }
        try await service.rename(to: name, for: friends)
    }

    @discardableResult
    func add(code: String) async throws -> Friend {
        let service = try available()
        guard let profile else { throw DeliveryError.unavailable }
        guard code != profile.code else { throw FriendError.isSelf }
        let friend = try await service.lookup(code: code)
        try await service.add(friend, code: code, myName: profile.name)
        try setFriends(friends.filter { $0.id != friend.id } + [friend])
        return friend
    }

    func remove(_ friend: Friend) async throws {
        try await available().remove(friend)
        try setFriends(friends.filter { $0.id != friend.id })
    }

    /// 相手が追加してくれた分も含めて、一覧を取り直す
    func refresh() async throws {
        guard profile != nil else { return }
        try setFriends(await available().friends())
    }

    func leave() async throws {
        guard let profile else { return }
        try await available().leave(code: profile.code)
        try save { $0 = Saved() }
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
        guard profile != nil, let service, !isCollecting else { return [] }
        isCollecting = true
        defer { isCollecting = false }
        let items = try await service.inbox()
        guard !items.isEmpty else { return [] }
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
        guard let service else { throw DeliveryError.unavailable }
        return service
    }

    private func valid(_ name: String) throws -> String {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        // サーバーのルールと同じ数え方にする
        guard !name.isEmpty, name.unicodeScalars.count <= Self.nameLimit else { throw FriendError.invalidName }
        return name
    }

    private func setFriends(_ friends: [Friend]) throws {
        try save { $0.friends = friends.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } }
    }

    /// 保存できたときだけ画面の状態を変える
    private func save(_ change: (inout Saved) -> Void) throws {
        var updated = saved
        change(&updated)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(updated).write(to: file, options: .atomic)
        saved = updated
    }
}
