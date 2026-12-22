import Foundation

struct Friend: Identifiable, Codable, Hashable, Sendable {
    /// 匿名の利用者 ID
    let id: String
    var name: String
}

/// フレンドから届いた箱の知らせ
struct InboxItem: Equatable, Sendable {
    let code: String
    let from: String
}

enum FriendError: Error, Equatable {
    case notFound, isSelf, refused, invalidName
}

/// フレンドの情報を置く場所。箱そのものは `BoxDelivery` で送り、ここではコードだけを知らせる
protocol FriendService: Sendable {
    /// 自分のコードと名前を登録する。登録済みなら名前を変える。他の人のコードなら `DeliveryError.codeTaken`
    func register(name: String, code: String) async throws
    /// フレンドの一覧に出ている自分の名前を直す
    func rename(to name: String, for friends: [Friend]) async throws
    func lookup(code: String) async throws -> Friend
    /// お互いの一覧に載せる。相手に外されていたら `FriendError.refused`
    func add(_ friend: Friend, code: String, myName: String) async throws
    /// 以後、この相手からは届かない
    func remove(_ friend: Friend) async throws
    func friends() async throws -> [Friend]
    func notify(_ friend: Friend, boxCode: String) async throws
    func inbox() async throws -> [InboxItem]
    func clear(_ item: InboxItem) async throws
    /// サーバーから、自分のフレンド情報をすべて消す
    func leave(code: String) async throws
}
