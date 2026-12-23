import Foundation

enum AccountProvider: String, Sendable {
    case apple = "apple.com", google = "google.com"

    var name: String { self == .apple ? "Apple" : "Google" }
}

/// Apple か Google のログイン画面から受け取るもの
enum SignInToken: Sendable {
    case apple(idToken: String, nonce: String, code: String?)
    case google(idToken: String, accessToken: String)
}

enum AccountError: Error, Equatable {
    /// ほかの端末で、もう使っているアカウント
    case alreadyUsed
    /// 同じメールアドレスで、もう一方のログイン方法を使っている
    case otherProvider
    /// 本人確認で、別のアカウントが選ばれた
    case mismatch
}

@MainActor
protocol AccountService: AnyObject {
    /// ログインしていなければ nil（匿名も含む）
    var provider: AccountProvider? { get }
    /// いまの匿名の利用者に結び付ける。利用者 ID は変わらない
    func link(_ token: SignInToken) async throws
    /// `alreadyUsed` になったアカウントに切り替える
    func switchToExisting() async throws
    func signOut() throws
    /// 消す前の本人確認
    func confirm(_ token: SignInToken) async throws
    /// この利用者が送った箱を、サーバーからすべて消す。`deleteUser` のあとではできない
    /// - Parameter onDelete: 1 つ消えるたびに、そのコードを渡す
    func deleteSentBoxes(_ onDelete: (String) throws -> Void) async throws
    func deleteUser() async throws
}
