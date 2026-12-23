import Foundation

struct Friend: Identifiable, Codable, Hashable, Sendable {
    /// 利用者 ID
    let id: String
    var name: String
}

/// フレンドから届いた箱の知らせ
struct InboxItem: Equatable, Sendable {
    let code: String
    let from: String
}

/// 検索で見つかった人
struct FoundUser: Identifiable, Hashable, Sendable {
    let id: String
    let handle: String
    let name: String
}

/// 自分の公開情報
struct Profile: Codable, Equatable, Sendable {
    var name: String
    var code: String
    /// ユーザー ID と、検索に出るか。あとから足したので、前の版の保存には無い
    var handle: String?
    var isListed: Bool?
}

/// 写真とひとこと。名前は `Profile` にある
struct ProfileCard: Codable, Equatable, Sendable {
    static let bioLimit = 60

    var bio: String?
    /// 小さな JPEG。無ければ、名前の 1 文字目を出す
    var icon: Data?
}

/// 自分で決めるユーザー ID
enum UserID {
    static let length = 4...15
    static let minimumQuery = 3

    /// 先頭の @ と大文字を吸収する。使えない文字があれば nil
    static func normalize(_ input: String) -> String? {
        let id = query(input)
        guard length.contains(id.count), let first = id.first, ("a"..."z").contains(first), id.allSatisfy(isAllowed),
              !id.contains(".."), !id.hasSuffix(".") else { return nil }
        return id
    }

    static func query(_ input: String) -> String {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return text.hasPrefix("@") ? String(text.dropFirst()) : text
    }

    /// 部分一致で探せるように、3 文字以上の部分をすべて並べる
    static func grams(_ id: String) -> [String] {
        let characters = Array(id)
        guard characters.count >= minimumQuery else { return [] }
        var grams: Set<String> = []
        for start in 0...(characters.count - minimumQuery) {
            for end in (start + minimumQuery)...characters.count { grams.insert(String(characters[start..<end])) }
        }
        return grams.sorted()
    }

    private static func isAllowed(_ character: Character) -> Bool {
        ("a"..."z").contains(character) || ("0"..."9").contains(character) || character == "_" || character == "."
    }
}

enum FriendError: Error, Equatable {
    case notFound, isSelf, refused, invalidName, invalidHandle, invalidBio, handleTaken, offensive
    /// 前のアカウントで送った箱
    case notMyBox
    /// もうフレンドか、相手に外されている
    case cannotRequest
}

/// フレンドの情報を置く場所。箱そのものは `BoxDelivery` で送り、ここではコードだけを知らせる
protocol FriendService: Sendable {
    /// 自分の情報を登録し直す。他の人のコードなら `DeliveryError.codeTaken`、ID なら `FriendError.handleTaken`
    func publish(_ profile: Profile) async throws
    /// 別の端末で登録した内容。無ければ nil
    func profile() async throws -> Profile?
    func publish(_ card: ProfileCard) async throws
    func myCard() async throws -> ProfileCard
    /// 登録が無い人の分は含まない
    func cards(of ids: [String]) async throws -> [String: ProfileCard]
    /// この端末を、通知の宛先にする
    func addDevice(_ token: String) async throws
    func removeDevice(_ token: String) async throws
    /// フレンドの一覧に出ている自分の名前を直す
    func rename(to name: String, for friends: [Friend]) async throws
    func lookup(code: String) async throws -> Friend
    /// お互いの一覧に載せる。相手に外されていたら `FriendError.refused`
    func add(_ friend: Friend, code: String, myName: String) async throws
    /// 以後、この相手からは届かない
    func remove(_ friend: Friend) async throws
    /// フレンドでない人にも使える。届いた申請と、出した申請も消す
    func block(_ friend: Friend) async throws
    /// 外した人と、ブロックした人
    func blocked() async throws -> [Friend]
    func report(_ target: ReportTarget, reason: ReportReason) async throws
    func friends() async throws -> [Friend]
    func notify(_ friend: Friend, boxCode: String) async throws
    func inbox() async throws -> [InboxItem]
    func clear(_ item: InboxItem) async throws
    /// サーバーから、自分のフレンド情報をすべて消す
    func leave(_ profile: Profile) async throws

    // 検索と申請

    func search(_ query: String) async throws -> [FoundUser]
    /// 相手が承認するまで、フレンドにはならない。もうフレンドか、外されていたら `FriendError.refused`
    func request(_ friend: Friend, myName: String) async throws
    func requests() async throws -> [Friend]
    func sentRequests() async throws -> [Friend]
    func approve(_ friend: Friend, myName: String) async throws
    func decline(_ friend: Friend) async throws
    func cancelRequest(to friend: Friend) async throws
}
