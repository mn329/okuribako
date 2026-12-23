@preconcurrency import FirebaseAuth
import Foundation
import GoogleSignIn

/// Firebase Authentication に、Apple / Google のログインを結び付ける
@MainActor
final class FirebaseAccount: AccountService {
    private let delivery: FirestoreDelivery
    /// もう使われていたアカウント。Apple の資格情報は 1 度しか使えないので、エラーに付いてくるものを使う
    private var existing: AuthCredential?
    private var appleCode: String?

    private var auth: Auth { delivery.auth }

    init(_ delivery: FirestoreDelivery) { self.delivery = delivery }

    var provider: AccountProvider? {
        auth.currentUser?.providerData.lazy.compactMap { AccountProvider(rawValue: $0.providerID) }.first
    }

    func link(_ token: SignInToken) async throws {
        try await delivery.run { [self] in
            _ = try await delivery.signIn()
            let credential = credential(token)
            do {
                _ = try await auth.currentUser!.link(with: credential)
            } catch let error as NSError where error.domain == AuthErrorDomain {
                switch error.code {
                case AuthErrorCode.credentialAlreadyInUse.rawValue:
                    existing = error.userInfo[AuthErrors.userInfoUpdatedCredentialKey] as? AuthCredential ?? credential
                    throw AccountError.alreadyUsed
                case AuthErrorCode.emailAlreadyInUse.rawValue, AuthErrorCode.accountExistsWithDifferentCredential.rawValue:
                    throw AccountError.otherProvider
                // 前回、結び付けた直後に通信が切れた
                case AuthErrorCode.providerAlreadyLinked.rawValue: break
                default: throw error
                }
            }
            // ルールがログイン済みと分かるように、新しいトークンに替える
            _ = try await auth.currentUser?.getIDTokenResult(forcingRefresh: true)
        }
    }

    func switchToExisting() async throws {
        guard let existing else { throw DeliveryError.unavailable }
        try await delivery.run { [self] in _ = try await auth.signIn(with: existing) }
        self.existing = nil
    }

    func signOut() throws {
        try auth.signOut()
        GIDSignIn.sharedInstance.signOut()
    }

    func confirm(_ token: SignInToken) async throws {
        if case .apple(_, _, let code) = token { appleCode = code }
        try await delivery.run { [self] in
            guard let user = auth.currentUser else { throw AccountError.mismatch }
            let id = user.uid, result: AuthDataResult
            do {
                result = try await user.reauthenticate(with: credential(token))
            } catch let error as NSError where error.domain == AuthErrorDomain
                && [AuthErrorCode.userMismatch.rawValue, AuthErrorCode.userNotFound.rawValue].contains(error.code) {
                throw AccountError.mismatch
            }
            // async 版の SDK（12.6.0）は、別のアカウントでもエラーを投げずに結果を返すので、自分で比べる
            guard result.user.uid == id else {
                // 確認しただけで、選んだアカウントの利用者を増やさない
                if result.additionalUserInfo?.isNewUser == true { try? await result.user.delete() }
                throw AccountError.mismatch
            }
        }
    }

    func deleteSentBoxes(_ onDelete: (String) throws -> Void) async throws { try await delivery.deleteSentBoxes(onDelete) }

    func deleteUser() async throws {
        let isGoogle = provider == .google, code = appleCode
        try await delivery.run { [self] in
            // Apple の許可の取り消しには、管理画面に Apple の鍵が要る。失敗しても、削除は止めない
            if let code { try? await auth.revokeToken(withAuthorizationCode: code) }
            try await auth.currentUser?.delete()
        }
        appleCode = nil
        if isGoogle { try? await GIDSignIn.sharedInstance.disconnect() }
    }

    private func credential(_ token: SignInToken) -> AuthCredential {
        switch token {
        case .apple(let idToken, let nonce, _): OAuthProvider.appleCredential(withIDToken: idToken, rawNonce: nonce, fullName: nil)
        case .google(let idToken, let accessToken): GoogleAuthProvider.credential(withIDToken: idToken, accessToken: accessToken)
        }
    }
}
