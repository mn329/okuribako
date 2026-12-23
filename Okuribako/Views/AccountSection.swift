import AuthenticationServices
import SwiftUI

/// Apple / Google のログイン。前に使ったアカウントなら、切り替えてよいかを聞く
struct SignInButtons: View {
    let runner: ActionRunner
    var isLarge = false
    /// 前の登録を戻し終えてから呼ぶ
    var onSignedIn: () -> Void = {}

    @Environment(AccountStore.self) private var account
    @Environment(FriendStore.self) private var friends
    @Environment(BoxStore.self) private var boxes
    @Environment(\.authorizationController) private var authorizationController

    private var hasSentBoxes: Bool { boxes.boxes.contains { $0.origin == .created && $0.shareCode != nil } }

    var body: some View {
        @Bindable var account = account
        Group {
            if isLarge {
                VStack(spacing: 12) {
                    large("Appleで続ける", symbol: "apple.logo", provider: .apple, isFilled: true)
                    if SignInFlow.canUseGoogle { large("Googleで続ける", symbol: "person.badge.key", provider: .google, isFilled: false) }
                }
            } else {
                Button { signIn(.apple) } label: { Label("Appleで続ける", systemImage: "apple.logo") }
                if SignInFlow.canUseGoogle {
                    Button { signIn(.google) } label: { Label("Googleで続ける", systemImage: "person.badge.key") }
                }
            }
        }
        .disabled(runner.isWorking)
        .confirmationDialog("前に使っていたアカウントです", isPresented: $account.isAskingToSwitch, titleVisibility: .visible) {
            Button("このアカウントに切り替える") {
                runner.run {
                    try await account.switchToExisting()
                    onSignedIn()
                }
            }
        } message: {
            Text(switchMessage)
        }
    }

    private func large(_ title: String, symbol: String, provider: AccountProvider, isFilled: Bool) -> some View {
        Button { signIn(provider) } label: {
            Label(title, systemImage: symbol)
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(isFilled ? .white : .black)
                .background(isFilled ? .black : .white, in: .capsule)
                .overlay { Capsule().strokeBorder(.black.opacity(isFilled ? 0 : 0.2)) }
        }
        .buttonStyle(.plain)
    }

    private var switchMessage: String {
        var message = "前の名前とフレンドに戻します。"
        if friends.profile != nil { message += "この端末でいま登録している名前とフレンドは消えます。" }
        if hasSentBoxes { message += "この端末からこれまでに送った箱は、サーバーから消せなくなります。" }
        return message
    }

    private func signIn(_ provider: AccountProvider) {
        runner.run {
            guard let token = try await SignInFlow.token(for: provider, apple: authorizationController) else { return }
            try await account.signIn(token, hasNothingToLose: !hasSentBoxes)
            if account.isSignedIn { onSignedIn() }
        }
    }
}

/// Apple / Google でログインする、またはログアウトする
struct AccountSection: View {
    let runner: ActionRunner

    @Environment(AccountStore.self) private var account
    @State private var isSigningOut = false

    var body: some View {
        Section {
            if let provider = account.provider {
                Label("\(provider.name)でログイン中", systemImage: "checkmark.seal.fill")
                Button("ログアウト") { isSigningOut = true }.disabled(runner.isWorking)
            } else {
                SignInButtons(runner: runner)
            }
        } header: {
            Text("アカウント")
        } footer: {
            Text(account.isSignedIn
                ? "機種変更しても、プロフィールとフレンドが戻ります。箱は端末の中にあるので、アカウントでは戻りません。"
                : "ログインすると、機種変更してもプロフィールとフレンドが戻り、ユーザーIDで探せるようになります。")
        }
        .confirmationDialog("ログアウトしますか？", isPresented: $isSigningOut, titleVisibility: .visible) {
            Button("ログアウト", role: .destructive) { runner.run { try await account.signOut() } }
        } message: {
            Text("箱は端末に残ります。フレンドは、もう一度ログインすると戻ります。ログアウト中は、送った箱をサーバーから消せません。")
        }
    }
}
