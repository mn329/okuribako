import AuthenticationServices
import SwiftUI

/// Apple / Google のログイン。前に使ったアカウントなら、切り替えてよいかを聞く
struct SignInButtons: View {
    let runner: ActionRunner
    /// 前の登録を戻し終えてから呼ぶ
    var onSignedIn: () -> Void = {}

    @Environment(AccountStore.self) private var account
    @Environment(FriendStore.self) private var friends
    @Environment(BoxStore.self) private var boxes
    @Environment(\.authorizationController) private var authorizationController

    private var hasSentBoxes: Bool { boxes.boxes.contains { $0.origin == .created && $0.shareCode != nil } }

    var body: some View {
        @Bindable var account = account
        VStack(spacing: 12) {
            AppleButton { signIn(.apple) }.frame(height: 50)
            if SignInFlow.canUseGoogle { googleButton }
            AgreementNote().padding(.top, 4)
        }
        .disabled(runner.isWorking)
        .alert("前に使っていたアカウントです", isPresented: $account.isAskingToSwitch) {
            Button("キャンセル", role: .cancel) {}
            Button("切り替える") {
                runner.run {
                    try await account.switchToExisting()
                    onSignedIn()
                }
            }
        } message: {
            Text(switchMessage)
        }
    }

    /// Google の決まりに合わせた、白地に G マークのボタン
    private var googleButton: some View {
        Button { signIn(.google) } label: {
            HStack(spacing: 8) {
                if let logo = SignInFlow.googleLogo { Image(uiImage: logo).resizable().scaledToFit().frame(width: 18, height: 18).accessibilityHidden(true) }
                Text("Googleで続ける").font(.system(size: 19, weight: .medium)).foregroundStyle(Color(white: 0.12))
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(.white, in: .rect(cornerRadius: AppleButton.cornerRadius))
            .overlay { RoundedRectangle(cornerRadius: AppleButton.cornerRadius).strokeBorder(Color(white: 0.46)) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private var switchMessage: String {
        var message = "前に登録した名前とフレンドに戻ります。"
        if friends.profile != nil { message += "この iPhone でいま登録している名前とフレンドは消えます。" }
        if hasSentBoxes { message += "この iPhone からこれまでに送った箱は、取り消せなくなります。" }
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

/// Apple が用意しているボタン
private struct AppleButton: UIViewRepresentable {
    static let cornerRadius = 25.0
    let action: () -> Void

    func makeUIView(context: Context) -> ASAuthorizationAppleIDButton {
        let button = ASAuthorizationAppleIDButton(type: .continue, style: .black)
        button.cornerRadius = Self.cornerRadius
        button.accessibilityLabel = "Appleで続ける"
        button.addTarget(context.coordinator, action: #selector(Coordinator.tap), for: .touchUpInside)
        return button
    }

    func updateUIView(_ button: ASAuthorizationAppleIDButton, context: Context) {
        context.coordinator.action = action
        button.isEnabled = context.environment.isEnabled
    }

    func makeCoordinator() -> Coordinator { Coordinator(action: action) }

    @MainActor
    final class Coordinator: NSObject {
        var action: () -> Void
        init(action: @escaping () -> Void) { self.action = action }
        @objc func tap() { action() }
    }
}

enum SettingsPage: Hashable { case profile }

/// 自分のプロフィールのカード。押すと、プロフィール設定を開く
struct ProfileCardRow: View {
    @Environment(AccountStore.self) private var account
    @Environment(FriendStore.self) private var friends

    var body: some View {
        NavigationLink(value: SettingsPage.profile) {
            HStack(spacing: 16) {
                AvatarView(name: account.profile?.name ?? "", icon: account.profile == nil ? nil : friends.myCard.icon, size: 64)
                VStack(alignment: .leading, spacing: 3) {
                    Text(account.profile?.name ?? "プロフィール設定").font(.title3.bold())
                    Text(detail).font(.subheadline).foregroundStyle(.secondary)
                    if account.profile != nil, let bio = friends.myCard.bio { Text(bio).font(.footnote).foregroundStyle(.secondary).lineLimit(1) }
                }
            }
            .padding(.vertical, 6)
        }
        .accessibilityIdentifier("my-profile")
    }

    private var detail: String {
        guard account.isSignedIn else { return "ログインして名前とIDを決める" }
        guard let profile = account.profile else { return "名前とIDを決める" }
        return profile.handle.map { "@\($0)" } ?? "ユーザーIDを決める"
    }
}

/// ログアウトとアカウントの削除。押し間違えないよう、設定のいちばん下に置く
struct AccountSection: View {
    let runner: ActionRunner

    @Environment(\.authorizationController) private var authorizationController
    @Environment(AccountStore.self) private var account
    @Environment(BoxStore.self) private var boxes
    @State private var isSigningOut = false
    @State private var isDeleting = false

    var body: some View {
        Section {
            if let provider = account.provider { Text("\(provider.name)でログイン中").foregroundStyle(.secondary) }
            Button("ログアウト") { isSigningOut = true }
                .foregroundStyle(.primary)
                .alert("ログアウトしますか？", isPresented: $isSigningOut) {
                    Button("キャンセル", role: .cancel) {}
                    Button("ログアウト", role: .destructive) { runner.run { try await account.signOut() } }
                } message: {
                    Text("箱はこの iPhone に残ります。\nログアウト中は、送った箱を取り消せません。")
                }
            Button("アカウントを削除", role: .destructive) { isDeleting = true }
                .alert("アカウントを削除しますか？", isPresented: $isDeleting) {
                    Button("キャンセル", role: .cancel) {}
                    Button("削除する", role: .destructive, action: delete)
                } message: {
                    Text("プロフィール、フレンド、送った箱がサーバーから消え、元に戻せません。\n\nまだ開けていない相手は、箱を開けられなくなります。")
                }
        } header: {
            Text("アカウント")
        } footer: {
            Text("機種変更すると、フレンドは戻りますが、箱は戻りません。")
        }
        .disabled(runner.isWorking)
    }

    private func delete() {
        runner.run {
            guard
                let provider = account.provider,
                let token = try await SignInFlow.tokenForDeletion(of: provider, apple: authorizationController)
            else { return }
            try await account.delete(confirmedBy: token, boxes: boxes)
        }
    }
}
