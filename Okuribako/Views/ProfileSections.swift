import AuthenticationServices
import SwiftUI

/// 名前を決める、または変える
struct NameSection: View {
    let runner: ActionRunner

    @Environment(FriendStore.self) private var friends
    @State private var name = ""

    var body: some View {
        Section {
            TextField("名前（ニックネーム）", text: $name).submitLabel(.done)
            Button { runner.run { try await save() } } label: {
                ProgressLabel(friends.profile == nil ? "登録する" : "名前を変える", isWorking: runner.isWorking)
            }
            .disabled(trimmed.isEmpty || trimmed == friends.profile?.name || runner.isWorking)
        } header: {
            Text("あなたの名前")
        } footer: {
            Text("登録すると、フレンドを選ぶだけで箱を届けられます。名前は、フレンドと、あなたのフレンドコードかユーザーIDを知っている人に表示されます。サーバー（Firebase）に保存されます。")
        }
        .onChange(of: friends.profile?.name, initial: true) { _, saved in if let saved { name = saved } }
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func save() async throws {
        if friends.profile == nil { try await friends.join(name: name) } else { try await friends.rename(to: name) }
    }
}

/// Apple / Google でログインする、またはログアウトする
struct AccountSection: View {
    let runner: ActionRunner

    @Environment(AccountStore.self) private var account
    @Environment(FriendStore.self) private var friends
    @Environment(BoxStore.self) private var boxes
    @Environment(\.authorizationController) private var authorizationController
    @State private var isSigningOut = false

    var body: some View {
        @Bindable var account = account
        Section {
            if let provider = account.provider {
                Label("\(provider.name)でログイン中", systemImage: "checkmark.seal.fill")
                Button("ログアウト") { isSigningOut = true }.disabled(runner.isWorking)
            } else {
                Button { signIn(.apple) } label: { Label("Appleで続ける", systemImage: "apple.logo") }
                if SignInFlow.canUseGoogle {
                    Button { signIn(.google) } label: { Label("Googleで続ける", systemImage: "person.badge.key") }
                }
            }
        } header: {
            Text("アカウント")
        } footer: {
            Text(account.isSignedIn
                ? "機種変更しても、名前とフレンドが戻ります。箱は端末の中にあるので、アカウントでは戻りません。"
                : "ログインすると、機種変更しても名前とフレンドが戻り、ユーザーIDで探せるようになります。ログインしなくても、箱は送り合えます。")
        }
        .disabled(runner.isWorking)
        .confirmationDialog("前に使っていたアカウントです", isPresented: $account.isAskingToSwitch, titleVisibility: .visible) {
            Button("このアカウントに切り替える") { runner.run { try await account.switchToExisting() } }
        } message: {
            Text(switchMessage)
        }
        .confirmationDialog("ログアウトしますか？", isPresented: $isSigningOut, titleVisibility: .visible) {
            Button("ログアウト", role: .destructive) { runner.run { try account.signOut() } }
        } message: {
            Text("箱は端末に残ります。フレンドは、もう一度ログインすると戻ります。ログアウト中は、送った箱をサーバーから消せません。")
        }
    }

    private var switchMessage: String {
        var message = "前の名前とフレンドに戻します。"
        if friends.profile != nil { message += "この端末でいま登録している名前とフレンドは消えます。" }
        if boxes.boxes.contains(where: { $0.origin == .created && $0.shareCode != nil }) { message += "この端末からこれまでに送った箱は、サーバーから消せなくなります。" }
        return message
    }

    private func signIn(_ provider: AccountProvider) {
        runner.run {
            guard let token = try await SignInFlow.token(for: provider, apple: authorizationController) else { return }
            try await account.signIn(token)
        }
    }
}

/// ユーザー ID と、検索に出るかどうか。ログインした人だけが使う
struct UserIDSection: View {
    let runner: ActionRunner

    @Environment(FriendStore.self) private var friends
    @State private var input = ""
    @State private var isListed = false

    private var handle: String? { UserID.normalize(input) }
    private var isChanged: Bool { handle != friends.profile?.handle || isListed != (friends.profile?.isListed ?? false) }

    var body: some View {
        Section {
            HStack(spacing: 2) {
                Text("@").foregroundStyle(.secondary).accessibilityHidden(true)
                TextField("minami_1225", text: $input)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.asciiCapable)
                    .submitLabel(.done)
                    .accessibilityLabel("ユーザーID")
            }
            Toggle("検索で見つかるようにする", isOn: $isListed)
            Button { runner.run { try await friends.setHandle(input, isListed: isListed) } } label: {
                ProgressLabel("ユーザーIDを保存", isWorking: runner.isWorking)
            }
            .disabled(handle == nil || !isChanged || runner.isWorking)
        } header: {
            Text("ユーザーID")
        } footer: {
            Text("英小文字で始まる 4〜15 文字の英数字と _。\n「検索で見つかるようにする」をオンにすると、知らない人にも ID と名前が見えます。オフのあいだは、ID を正しく入力しても見つかりません。フレンドになるには、あなたの承認が必要です。")
        }
        .onChange(of: friends.profile, initial: true) { _, profile in
            if let handle = profile?.handle { input = handle }
            isListed = profile?.isListed ?? false
        }
    }
}
