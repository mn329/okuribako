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
                icon = try await ImageProcessor.processIcon(pickerItem.loadData())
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
