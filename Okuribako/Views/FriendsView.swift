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
    @Environment(AccountStore.self) private var account
    @State private var name = ""
    @State private var input = ""
    @State private var query = ""
    /// nil なら、まだ探していない
    @State private var results: [FoundUser]?
    @State private var runner = ActionRunner()
    @State private var isRenaming = false
    @State private var isLeaving = false
    @State private var removing: Friend?

    private var code: String? { ShareCode.normalize(input) }

    var body: some View {
        Form {
            if let profile = friends.profile {
                if !friends.requests.isEmpty { requestSection }
                if !friends.friends.isEmpty { listSection }
                mySection(profile)
                addSection
                searchSection(profile)
                leaveSection
            } else {
                NameSection(runner: runner)
            }
        }
        .navigationTitle("フレンド")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if input.isEmpty, let invitation { input = ShareCode.display(invitation) } }
        // 相手が追加してくれた分を出す。通信できなければ、前の一覧のまま
        .task { try? await friends.refresh() }
        .refreshable { await runner.perform { try await friends.refresh() } }
        .errorAlert(runner)
        .alert("名前を変える", isPresented: $isRenaming) {
            TextField("名前", text: $name)
            Button("変更") { runner.run { try await friends.rename(to: name) } }
            Button("キャンセル", role: .cancel) {}
        }
        .confirmationDialog(
            "\(removing?.name ?? "")さんを外しますか？",
            isPresented: Binding(presenting: $removing), titleVisibility: .visible, presenting: removing
        ) { friend in
            Button("フレンドから外す", role: .destructive) { runner.run { try await friends.remove(friend) } }
        } message: { _ in
            Text("この相手からは、フレンドとして箱が届かなくなります。相手のほうから追加し直すこともできません。")
        }
        .confirmationDialog("フレンド機能をやめますか？", isPresented: $isLeaving, titleVisibility: .visible) {
            Button("やめて情報を消す", role: .destructive) { runner.run { try await friends.leave() } }
        } message: {
            Text("名前、コード、フレンドの一覧をサーバーから消します。届いた箱と、送った箱は残ります。")
        }
    }

    private func mySection(_ profile: Profile) -> some View {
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
            Button(action: add) { ProgressLabel("フレンドに追加", isWorking: runner.isWorking) }
                .disabled(code == nil || runner.isWorking)
        } header: {
            Text("コードで追加")
        } footer: {
            Text("どちらかが追加すれば、お互いのフレンドになります。相手には、あなたの名前が表示されます。")
        }
    }

    private var requestSection: some View {
        Section {
            ForEach(friends.requests) { person in
                HStack {
                    Label(person.name, systemImage: "person.crop.circle.badge.questionmark")
                    Spacer()
                    Button("承認") { runner.run { try await friends.approve(person) } }
                        .buttonStyle(.borderedProminent)
                        .foregroundStyle(.black)
                        .accessibilityLabel("\(person.name)さんを承認")
                    Button("断る") { runner.run { try await friends.decline(person) } }
                        .buttonStyle(.bordered)
                        .accessibilityLabel("\(person.name)さんを断る")
                }
                .disabled(runner.isWorking)
            }
        } header: {
            Text("届いた申請")
        } footer: {
            Text("名前は、相手が自分で決めたものです。心当たりのない人は断ってください。相手には知らされません。")
        }
    }

    @ViewBuilder
    private func searchSection(_ profile: Profile) -> some View {
        if account.isSignedIn {
            Section {
                TextField("minami", text: $query)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.asciiCapable)
                    .submitLabel(.search)
                    .onSubmit(search)
                    .onChange(of: query) { results = nil }
                    .accessibilityLabel("探すユーザーID")
                Button(action: search) { ProgressLabel("探す", isWorking: runner.isWorking) }
                    .disabled(UserID.query(query).count < UserID.minimumQuery || runner.isWorking)
                if let results {
                    if results.isEmpty { Text("見つかりませんでした").foregroundStyle(.secondary) }
                    ForEach(results) { resultRow($0) }
                }
                ForEach(friends.sentRequests) { person in
                    HStack {
                        Label("\(person.name)さんの承認待ち", systemImage: "hourglass")
                        Spacer()
                        Button("取り消す") { runner.run { try await friends.cancelRequest(to: person) } }.buttonStyle(.borderless)
                    }
                }
            } header: {
                Text("ユーザーIDで探す")
            } footer: {
                Text("ID の一部（3 文字以上）で探せます。見つかるのは、検索に出ることを選んだ人だけです。相手が承認すると、フレンドになります。" + (profile.handle == nil ? "\n自分も見つけてもらうには、設定でユーザーIDを決めてください。" : ""))
            }
        } else {
            AccountSection(runner: runner)
        }
    }

    private func resultRow(_ user: FoundUser) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(user.name)
                Text("@\(user.handle)").font(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            if friends.friends.contains(where: { $0.id == user.id }) {
                Text("フレンド").foregroundStyle(.secondary)
            } else if friends.sentRequests.contains(where: { $0.id == user.id }) {
                Text("申請中").foregroundStyle(.secondary)
            } else {
                Button("申請") { runner.run { try await request(user) } }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("\(user.name)さんに申請")
            }
        }
    }

    private func search() {
        runner.run { results = try await friends.search(query) }
    }

    private func request(_ user: FoundUser) async throws {
        do {
            try await friends.request(user)
        } catch FriendError.refused {
            throw FriendError.cannotRequest
        }
    }

    private var listSection: some View {
        Section("フレンド") {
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
            Button("フレンド機能をやめる", role: .destructive) { isLeaving = true }.disabled(runner.isWorking)
        }
    }

    private func message(_ profile: Profile) -> String {
        """
        「おくりばこ」でフレンドになりましょう🎁
        アプリの「フレンド」でコード \(ShareCode.display(profile.code)) を入力してください
        \(ShareCode.friendLink(for: profile.code).absoluteString)
        """
    }

    private func add() {
        guard let code else { return }
        Task {
            await runner.perform {
                try await friends.add(code: code)
                input = ""
            }
        }
    }
}
