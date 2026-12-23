import Foundation

/// 相手に伝える 8 桁のコード。読み間違えやすい I・O・0・1 は使わない
enum ShareCode {
    static let alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
    static let length = 8

    static func generate() -> String {
        String((0..<length).map { _ in alphabet.randomElement()! })
    }

    /// 小文字・空白・ハイフンの違いを吸収する。コードとしてあり得なければ nil
    static func normalize(_ input: String) -> String? {
        let ignored: Set<Character> = ["-", "ー", "−", "–", "—", "－"]
        let code = input.uppercased().filter { !$0.isWhitespace && !ignored.contains($0) }
        guard code.count == length, code.allSatisfy(alphabet.contains) else { return nil }
        return code
    }

    static func display(_ code: String) -> String {
        "\(code.prefix(4))-\(code.dropFirst(4))"
    }

    static func link(for code: String) -> URL {
        URL(string: "okuribako://receive/\(code)")!
    }

    static func friendLink(for code: String) -> URL {
        URL(string: "okuribako://friend/\(code)")!
    }

    static func code(from url: URL) -> String? { code(from: url, host: "receive") }

    static func friendCode(from url: URL) -> String? { code(from: url, host: "friend") }

    /// 読み取った QR の中身。フレンド用のリンクでなければ nil
    static func friendCode(fromQR text: String) -> String? { URL(string: text).flatMap { friendCode(from: $0) } }

    private static func code(from url: URL, host: String) -> String? {
        guard url.scheme == "okuribako", url.host() == host else { return nil }
        return normalize(url.lastPathComponent)
    }
}
