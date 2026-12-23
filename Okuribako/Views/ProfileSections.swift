import AuthenticationServices
import PhotosUI
import SwiftUI

/// 写真・名前・ユーザー ID・ひとことを、まとめて決める。保存は右上
struct ProfileEditor<Header: View, Footer: View>: View {
    let runner: ActionRunner
    var saveLabel: String?
    var onSaved: () -> Void = {}
    /// 入力欄の上と下に足すもの
    @ViewBuilder var header: Header
    @ViewBuilder var footer: Footer

    @Environment(FriendStore.self) private var friends
    @Environment(AccountStore.self) private var account
    @State private var name = ""
    @State private var handle = ""
    @State private var isListed = true
    @State private var bio = ""
    @State private var icon: Data?
    @State private var pickerItem: PhotosPickerItem?
    @FocusState private var focus: Field?

    private enum Field { case name, handle, bio }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var card: ProfileCard {
        let bio = bio.trimmingCharacters(in: .whitespacesAndNewlines)
        return ProfileCard(bio: bio.isEmpty ? nil : bio, icon: icon)
    }
    private var isHandleValid: Bool { UserID.query(handle).isEmpty || UserID.normalize(handle) != nil }
    private var isChanged: Bool {
        guard let profile = friends.profile else { return true }
        return trimmedName != profile.name || card != friends.myCard
            || (UserID.normalize(handle) ?? profile.handle) != profile.handle
            || (profile.handle != nil && isListed != (profile.isListed ?? false))
    }

    var body: some View {
        Form {
            header
            fields
            footer
        }
        .warmForm()
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                if runner.isWorking {
                    ProgressView()
                } else {
                    Button(saveLabel ?? (friends.profile == nil ? "登録する" : "保存する"), action: save)
                        .disabled(trimmedName.isEmpty || !isHandleValid || !isChanged)
                }
            }
        }
    }

    private func save() {
        focus = nil
        runner.run {
            try await friends.saveProfile(name: name, handle: handle, isListed: isListed, card: card)
            onSaved()
        }
    }

    @ViewBuilder
    private var fields: some View {
        // PhotosPicker のラベルは、画面の外からも呼ばれうる
        let shownName = trimmedName, shownIcon = icon
        Section {
            VStack(spacing: 10) {
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    AvatarView(name: shownName, icon: shownIcon, size: 96)
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "camera.fill")
                                .font(.system(size: 14))
                                .foregroundStyle(.white)
                                .frame(width: 32, height: 32)
                                .background(Color.brand, in: .circle)
                                .overlay { Circle().strokeBorder(.white, lineWidth: 2) }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(icon == nil ? "写真を選ぶ" : "写真を変える")
                if icon != nil {
                    Button("写真を外す") {
                        icon = nil
                        pickerItem = nil
                    }
                    .font(.footnote)
                    .buttonStyle(.borderless)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .listRowBackground(Color.clear)
        .onChange(of: friends.profile, initial: true) { _, profile in
            guard let profile else { return }
            name = profile.name
            handle = profile.handle ?? handle
            // まだ ID が無い人には、見つけてもらえる設定をすすめる。保存するまでは出ない
            isListed = profile.handle == nil || profile.isListed == true
        }
        .onChange(of: friends.myCard, initial: true) { _, card in
            bio = card.bio ?? ""
            icon = card.icon
        }
        .task(id: pickerItem) {
            guard let pickerItem else { return }
            await runner.perform {
                guard let data = try await pickerItem.loadTransferable(type: Data.self) else { throw ImageProcessorError.unreadable }
                icon = try await ImageProcessor.processIcon(data)
            }
        }

        Section {
            TextField("名前（ニックネーム）", text: $name)
                .focused($focus, equals: .name)
                .submitLabel(.done)
            TextField("ひとこと（なくても大丈夫です）", text: $bio)
                .focused($focus, equals: .bio)
                .submitLabel(.done)
                .accessibilityLabel("ひとこと")
        } header: {
            Text("名前とひとこと")
        } footer: {
            Text("本名でなくても大丈夫です。写真・名前・ひとことは、フレンドと、あなたのコードかユーザーIDを知っている人に見えます。サーバー（Firebase）に保存されます。")
        }

        if account.isSignedIn {
            Section {
                HStack(spacing: 2) {
                    Text("@").foregroundStyle(.secondary).accessibilityHidden(true)
                    TextField("minami_1225", text: $handle)
                        .focused($focus, equals: .handle)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.asciiCapable)
                        .submitLabel(.done)
                        .accessibilityLabel("ユーザーID")
                }
                Toggle("検索で見つかるようにする", isOn: $isListed)
            } header: {
                Text("ユーザーID")
            } footer: {
                Text(isHandleValid
                    ? "友だちが、あなたを探すときに使います。英小文字で始まる 4〜15 文字の英数字と _。\n検索で見つかるようにすると、知らない人にも ID・写真・名前・ひとことが見えます。フレンドになるには、あなたの承認が必要です。"
                    : "英小文字で始まる 4〜15 文字の英数字と _ で決めてください。")
                    .foregroundStyle(isHandleValid ? Color.secondary : .red)
            }
        }
    }
}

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
