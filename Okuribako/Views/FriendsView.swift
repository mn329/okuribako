import SwiftUI

/// フレンドの登録・追加・一覧
struct FriendsView: View {
    /// リンクから開いたときの、相手のコード
    var invitation: String?

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            FriendsForm(invitation: invitation)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("閉じる", systemImage: "xmark", role: .close) { dismiss() }
                    }
                }
        }
        .preferredColorScheme(.dark)
    }
}

struct FriendsForm: View {
    var invitation: String?

    @Environment(FriendStore.self) private var friends
    @State private var name = ""
    @State private var input = ""
    @State private var isWorking = false
    @State private var isRenaming = false
    @State private var isLeaving = false
    @State private var removing: Friend?
    @State private var errorMessage: String?

    private var code: String? { ShareCode.normalize(input) }

    var body: some View {
        Form {
            if let profile = friends.profile {
                mySection(profile)
                addSection
                listSection
                leaveSection
            } else {
                joinSection
            }
        }
        .navigationTitle("フレンド")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if input.isEmpty, let invitation { input = ShareCode.display(invitation) } }
        // 相手が追加してくれた分を出す。通信できなければ、前の一覧のまま
        .task { try? await friends.refresh() }
        .refreshable { await perform { try await friends.refresh() } }
        .alert("うまくいきませんでした", isPresented: Binding(presenting: $errorMessage)) {} message: {
            Text(errorMessage ?? "")
        }
        .alert("名前を変える", isPresented: $isRenaming) {
            TextField("名前", text: $name)
            Button("変更") { Task { await perform { try await friends.rename(to: name) } } }
            Button("キャンセル", role: .cancel) {}
        }
        .confirmationDialog(
            "\(removing?.name ?? "")さんを外しますか？",
            isPresented: Binding(presenting: $removing), titleVisibility: .visible, presenting: removing
        ) { friend in
            Button("フレンドから外す", role: .destructive) { Task { await perform { try await friends.remove(friend) } } }
        } message: { _ in
            Text("この相手からは、フレンドとして箱が届かなくなります。相手のほうから追加し直すこともできません。")
        }
        .confirmationDialog("フレンド機能をやめますか？", isPresented: $isLeaving, titleVisibility: .visible) {
            Button("やめて情報を消す", role: .destructive) { Task { await perform { try await friends.leave() } } }
        } message: {
            Text("名前、コード、フレンドの一覧をサーバーから消します。届いた箱と、送った箱は残ります。")
        }
    }

    private var joinSection: some View {
        Section {
            TextField("名前（ニックネーム）", text: $name).submitLabel(.done)
            Button { Task { await perform { try await friends.join(name: name) } } } label: { progressLabel("はじめる") }
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || isWorking)
        } header: {
            Text("あなたの名前")
        } footer: {
            Text("フレンドになると、次からは相手を選ぶだけで箱を届けられます。\n名前は、あなたのフレンドコードを知っている人に表示されます。サーバー（Firebase）に保存されます。")
        }
    }

    private func mySection(_ profile: FriendStore.Profile) -> some View {
        Section {
            Text(ShareCode.display(profile.code))
                .font(.system(.title, design: .monospaced, weight: .bold))
                .frame(maxWidth: .infinity)
                .textSelection(.enabled)
                .accessibilityIdentifier("friend-code")
            ShareLink(item: message(profile)) { Label("コードを共有", systemImage: "square.and.arrow.up") }
            Button("名前を変える", systemImage: "pencil") {
                name = profile.name
                isRenaming = true
            }
        } header: {
            Text("\(profile.name)さんのフレンドコード")
        } footer: {
            Text("コードを知っている人は、あなたをフレンドに追加して箱を届けられます。信頼できる人だけに渡してください。")
        }
    }

    private var addSection: some View {
        Section {
            TextField("K7QM-3XPA", text: $input)
                .font(.system(.title3, design: .monospaced, weight: .semibold))
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .keyboardType(.asciiCapable)
                .submitLabel(.done)
                .accessibilityLabel("相手のフレンドコード")
            Button(action: add) { progressLabel("フレンドに追加") }
                .disabled(code == nil || isWorking)
        } header: {
            Text("コードで追加")
        } footer: {
            Text("どちらかが追加すれば、お互いのフレンドになります。相手には、あなたの名前が表示されます。")
        }
    }

    private var listSection: some View {
        Section("フレンド") {
            if friends.friends.isEmpty { Text("まだフレンドがいません").foregroundStyle(.secondary) }
            ForEach(friends.friends) { friend in
                HStack {
                    Label(friend.name, systemImage: "person.crop.circle.fill")
                    Spacer()
                    Button("\(friend.name)さんを外す", systemImage: "xmark") { removing = friend }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 32)
                }
            }
        }
    }

    private var leaveSection: some View {
        Section {
            Button("フレンド機能をやめる", role: .destructive) { isLeaving = true }.disabled(isWorking)
        }
    }

    private func progressLabel(_ title: String) -> some View {
        HStack {
            Text(title)
            if isWorking { Spacer(); ProgressView() }
        }
    }

    private func message(_ profile: FriendStore.Profile) -> String {
        """
        「おくりばこ」でフレンドになりましょう🎁
        アプリの「フレンド」でコード \(ShareCode.display(profile.code)) を入力してください
        \(ShareCode.friendLink(for: profile.code).absoluteString)
        """
    }

    private func add() {
        guard let code else { return }
        Task {
            await perform {
                try await friends.add(code: code)
                input = ""
            }
        }
    }

    private func perform(_ operation: () async throws -> Void) async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do { try await operation() } catch { errorMessage = userMessage(for: error) }
    }
}
