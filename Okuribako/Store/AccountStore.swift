import Foundation
import Observation

/// Apple / Google でのログイン。箱はログインしなくても送り合える。フレンドは、ログインした人だけが使える
@MainActor
@Observable
final class AccountStore {
    private(set) var provider: AccountProvider?
    /// もう使っているアカウントだったので、切り替えてよいか聞いている
    var isAskingToSwitch = false

    @ObservationIgnored private let service: (any AccountService)?
    @ObservationIgnored private let friends: FriendStore
    @ObservationIgnored private var hasRestored = false

    init(service: (any AccountService)?, friends: FriendStore) {
        self.service = service
        self.friends = friends
        provider = service?.provider
    }

    var isAvailable: Bool { service != nil }
    var isSignedIn: Bool { provider != nil }
    /// フレンド機能を使える人の登録。前の版ではログインせずに登録できたので、その人にもログインしてもらう
    var profile: Profile? { isSignedIn ? friends.profile : nil }

    /// - Parameter hasNothingToLose: この端末から送った箱が無い。名前の登録も無ければ、確認せずに前のアカウントへ入る
    func signIn(_ token: SignInToken, hasNothingToLose: Bool = false) async throws {
        let service = try available()
        do {
            try await service.link(token)
        } catch AccountError.alreadyUsed {
            if hasNothingToLose && friends.profile == nil { return try await switchToExisting() }
            isAskingToSwitch = true
            return
        }
        // 前の登録を戻し終えてから知らせる。先に知らせると、作り直しの画面が一瞬出る
        defer { provider = service.provider }
        try await friends.restore()
    }

    /// ログインは残っているのに登録が無いとき（入れ直したあとや、途中で通信が切れたとき）に戻す
    func restoreIfNeeded() async throws {
        // 起動の途中では、まだ読めていないことがある
        if provider == nil { provider = service?.provider }
        guard isSignedIn, !hasRestored, friends.profile == nil else { return }
        try await friends.restore()
        hasRestored = true
    }

    /// 切り替えると元の匿名の利用者には戻れないので、先にそのフレンド情報を片付ける
    func switchToExisting() async throws {
        let service = try available()
        isAskingToSwitch = false
        try await friends.leave()
        try await service.switchToExisting()
        defer { provider = service.provider }
        try await friends.restore()
    }

    func signOut() async throws {
        let service = try available()
        // ログアウトすると消せなくなるので、先に外す
        await friends.unregisterDevice()
        try service.signOut()
        provider = nil
        // 次に入るアカウントでも、戻せるまでやり直す
        hasRestored = false
        try friends.forget()
    }

    func delete(confirmedBy token: SignInToken, boxes: BoxStore) async throws {
        let service = try available()
        try await service.confirm(token)
        // 途中の箱は、消し終えたあとに届いて残ってしまう
        guard !boxes.isSendingAny else { throw DeliveryError.sending }
        // 利用者を消すと、送った箱を消せる人がいなくなる
        try await service.deleteSentBoxes { try boxes.forgetSent($0) }
        // 登録が端末に無いまま消すと、サーバーに残って、だれも消せなくなる
        if friends.profile == nil { try await friends.restore() }
        try await friends.leave()
        try await service.deleteUser()
        provider = nil
        hasRestored = false
        try friends.forget()
    }

    private func available() throws -> any AccountService {
        guard let service else { throw DeliveryError.unavailable }
        return service
    }
}
