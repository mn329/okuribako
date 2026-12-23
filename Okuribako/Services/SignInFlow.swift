import AuthenticationServices
import CryptoKit
import FirebaseCore
import GoogleSignIn
import SwiftUI

/// Apple / Google のログイン画面を出して、結果を受け取る。途中でやめたら nil
@MainActor
enum SignInFlow {
    static func token(for provider: AccountProvider, apple controller: AuthorizationController) async throws -> SignInToken? {
        #if DEBUG
        // エミュレータでは、本物のログイン画面の代わりに、決めた利用者としてログインする
        if let name = ProcessInfo.processInfo.environment["OKURIBAKO_TEST_ACCOUNT"] {
            return .google(idToken: #"{"sub":"\#(name)","email":"\#(name)@example.com","email_verified":true}"#, accessToken: "")
        }
        #endif
        return switch provider {
        case .apple: try await apple(controller)
        case .google: try await google()
        }
    }

    /// 削除の前の確認。Google は、残っているログインを使って画面を出さずに済ませる。
    /// Apple は、連携を取り消すための番号をもらうのに、毎回 Apple の画面が要る
    static func tokenForDeletion(of provider: AccountProvider, apple controller: AuthorizationController) async throws -> SignInToken? {
        if provider == .google, let clientID = googleClientID, GIDSignIn.sharedInstance.hasPreviousSignIn() {
            GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
            if let user = try? await GIDSignIn.sharedInstance.restorePreviousSignIn(), let idToken = user.idToken?.tokenString {
                return .google(idToken: idToken, accessToken: user.accessToken.tokenString)
            }
        }
        return try await token(for: provider, apple: controller)
    }

    /// SDK に入っている G マーク
    static let googleLogo: UIImage? = Bundle.main.url(forResource: "GoogleSignIn_GoogleSignIn", withExtension: "bundle")
        .flatMap(Bundle.init(url:))
        .flatMap { UIImage(named: "google", in: $0, with: nil) }

    /// 設定ファイルと、戻ってくるための URL がそろっているか。無いまま呼ぶと SDK が落ちる
    static var canUseGoogle: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.environment["OKURIBAKO_TEST_ACCOUNT"] != nil { return true }
        #endif
        guard let clientID = googleClientID else { return false }
        let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] ?? []
        let schemes = types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        return schemes.contains(clientID.split(separator: ".").reversed().joined(separator: "."))
    }

    /// Google のログイン画面から戻ってきた URL なら true
    static func handle(_ url: URL) -> Bool { GIDSignIn.sharedInstance.handle(url) }

    private static let googleClientID: String? = {
        guard let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") else { return nil }
        return NSDictionary(contentsOfFile: path)?["CLIENT_ID"] as? String
    }()

    private static func google() async throws -> SignInToken? {
        guard let clientID = googleClientID, let presenter = topViewController else { throw DeliveryError.unavailable }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        do {
            let user = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter).user
            guard let idToken = user.idToken?.tokenString else { throw DeliveryError.unavailable }
            return .google(idToken: idToken, accessToken: user.accessToken.tokenString)
        } catch let error as NSError where error.domain == kGIDSignInErrorDomain && error.code == GIDSignInError.canceled.rawValue {
            return nil
        }
    }

    /// 英数字だけにする。Firebase の SDK は記号を変換せずに送るので、Base64 の「+」が空白に化けて照合に失敗する
    static func makeNonce() -> String {
        SymmetricKey(size: .bits256).withUnsafeBytes { $0.map { String(format: "%02x", $0) }.joined() }
    }

    private static func apple(_ controller: AuthorizationController) async throws -> SignInToken? {
        // 盗み見た応答を使い回されないよう、毎回違う値を混ぜる
        let nonce = makeNonce()
        // 名前とメールアドレスは使わないので、求めない
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.nonce = SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()
        do {
            guard
                case .appleID(let credential) = try await controller.performRequest(request),
                let idToken = credential.identityToken.flatMap({ String(data: $0, encoding: .utf8) })
            else { throw DeliveryError.unavailable }
            return .apple(idToken: idToken, nonce: nonce, code: credential.authorizationCode.flatMap { String(data: $0, encoding: .utf8) })
        } catch ASAuthorizationError.canceled {
            return nil
        }
    }

    private static var topViewController: UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        var top = scenes.first { $0.activationState == .foregroundActive }?.keyWindow?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }
}
