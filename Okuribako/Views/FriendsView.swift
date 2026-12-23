import SwiftUI

/// フレンドの一覧。追加・招待・相手のページへの入り口
struct FriendsView: View {
    /// リンクから開いたときの、相手のコード
    @Binding var invitation: String?
    /// この人に贈る箱を作り始める
    var onGift: (Friend) -> Void

    @Environment(FriendStore.self) private var friends
    @State private var runner = ActionRunner()
    @State private var isAdding = false
    @State private var isInviting = false
    @State private var code = ""

    var body: some View {
        NavigationStack {
            Group {
                if let profile = friends.profile {
                    Form {
                        if !friends.requests.isEmpty { requestSection }
                        mySection(profile)
                        listSection
                        if !friends.sentRequests.isEmpty { waitingSection }
                    }
                    .warmForm()
                } else {
                    RegistrationForm(runner: runner)
                }
            }
            .navigationTitle("フレンド")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if friends.profile != nil {
                    ToolbarItem(placement: .primaryAction) {
                        Button("フレンドを追加", systemImage: "person.badge.plus") { isAdding = true }
                    }
                }
            }
            .navigationDestination(for: Friend.self) { FriendDetailView(friend: $0, onGift: onGift) }
        }
        .preferredColorScheme(.light)
        .sheet(isPresented: $isAdding, onDismiss: { code = "" }) {
            NavigationStack {
                AddFriendForm(code: code) { isAdding = false }
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("閉じる", systemImage: "xmark", role: .close) { isAdding = false }
                        }
                    }
            }
            .tint(.brand)
        }
        .sheet(isPresented: $isInviting) { if let profile = friends.profile { InviteView(profile: profile).tint(.brand) } }
        .onChange(of: invitation, initial: true) { openInvitation() }
        .onChange(of: friends.profile == nil) { openInvitation() }
        // 相手が追加してくれた分を出す。通信できなければ、前の一覧のまま
        .task(id: friends.profile == nil) { try? await reload() }
        .refreshable { await runner.perform { try await reload() } }
        .errorAlert(runner)
    }

    /// 登録がまだなら、登録が終わってから出す
    private func openInvitation() {
        guard let invitation, friends.profile != nil else { return }
        code = ShareCode.display(invitation)
        self.invitation = nil
        isAdding = true
    }

    private func reload() async throws {
        try await friends.refresh()
        await friends.loadCards(for: (friends.friends + friends.requests + friends.sentRequests).map(\.id))
    }

    private func mySection(_ profile: Profile) -> some View {
        Section {
            NavigationLink { ProfileEditView() } label: {
                PersonRow(name: profile.name, card: friends.myCard, detail: profile.handle.map { "@\($0)" } ?? "ユーザーIDを決める")
            }
            .accessibilityIdentifier("my-profile")
            Button { isInviting = true } label: { Label("友だちを招待", systemImage: "qrcode") }
        } header: {
            Text("あなた")
        }
    }

    private var requestSection: some View {
        Section {
            ForEach(friends.requests) { person in
                VStack(alignment: .leading, spacing: 10) {
                    PersonRow(name: person.name, card: friends.cards[person.id])
                    HStack {
                        Button { runner.run { try await friends.approve(person) } } label: { Text("承認").frame(maxWidth: .infinity) }
                            .buttonStyle(.borderedProminent)
                            .accessibilityLabel("\(person.name)さんを承認")
                        Button { runner.run { try await friends.decline(person) } } label: { Text("断る").frame(maxWidth: .infinity) }
                            .buttonStyle(.bordered)
                            .accessibilityLabel("\(person.name)さんを断る")
                    }
                }
                .padding(.vertical, 4)
                .disabled(runner.isWorking)
            }
        } header: {
            Text("届いた申請")
        } footer: {
            Text("名前と写真は、相手が自分で決めたものです。心当たりのない人は断ってください。相手には知らされません。")
        }
    }

    private var listSection: some View {
        Section("フレンド") {
            ForEach(friends.friends) { friend in
                NavigationLink(value: friend) { PersonRow(name: friend.name, card: friends.cards[friend.id]) }
                    .accessibilityIdentifier("friend-\(friend.name)")
            }
            if friends.friends.isEmpty {
                VStack(spacing: 12) {
                    Text("まだフレンドがいません").font(.headline)
                    Text("フレンドになると、選ぶだけで箱を届けられます。").font(.footnote).foregroundStyle(.secondary)
                    Button("フレンドを探す") { isAdding = true }.buttonStyle(.borderedProminent)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }
        }
    }

    private var waitingSection: some View {
        Section("承認を待っています") {
            ForEach(friends.sentRequests) { person in
                HStack {
                    PersonRow(name: person.name, card: friends.cards[person.id])
                    Spacer()
                    Button("取り消す") { runner.run { try await friends.cancelRequest(to: person) } }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("\(person.name)さんへの申請を取り消す")
                }
            }
        }
    }
}

/// まだ登録していない人に、アカウントとプロフィールを決めてもらう
struct RegistrationForm: View {
    let runner: ActionRunner

    @Environment(AccountStore.self) private var account

    var body: some View {
        ProfileEditor(runner: runner) {
            if !account.isSignedIn { AccountSection(runner: runner) }
        } footer: {}
    }
}

/// ID で探すか、コードを入力してフレンドになる
struct AddFriendForm: View {
    var onAdded: () -> Void
    /// リンクや QR から来た。入力中に欄を並べ替えると落ちるので、開いたときに決める
    private let startsWithCode: Bool

    @Environment(FriendStore.self) private var friends
    @Environment(AccountStore.self) private var account
    @State private var input: String
    @State private var query = ""
    /// nil なら、まだ探していない
    @State private var results: [FoundUser]?
    @State private var runner = ActionRunner()

    init(code: String = "", onAdded: @escaping () -> Void) {
        _input = State(initialValue: code)
        startsWithCode = !code.isEmpty
        self.onAdded = onAdded
    }

    private var code: String? { ShareCode.normalize(input) }

    var body: some View {
        Group {
            if friends.profile == nil {
                RegistrationForm(runner: runner)
            } else {
                Form {
                    if startsWithCode {
                        codeSection
                        searchSection
                    } else {
                        searchSection
                        codeSection
                    }
                }
                .warmForm()
            }
        }
        .navigationTitle("フレンドを追加")
        .navigationBarTitleDisplayMode(.inline)
        .errorAlert(runner)
        .preferredColorScheme(.light)
    }

    private var codeSection: some View {
        Section {
            TextField("K7QM-3XPA", text: $input)
                .font(.system(.title3, design: .monospaced, weight: .semibold))
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .keyboardType(.asciiCapable)
                .submitLabel(.done)
                .accessibilityLabel("相手のフレンドコード")
            Button {
                guard let code else { return }
                runner.run {
                    try await friends.add(code: code)
                    onAdded()
                }
            } label: { ProgressLabel("フレンドに追加", isWorking: runner.isWorking) }
                .disabled(code == nil || runner.isWorking)
        } header: {
            Text("コードで追加")
        } footer: {
            Text("相手の「友だちを招待」に出るコードです。QR コードなら、iPhone のカメラで読むだけで、この画面が開きます。追加すると、お互いのフレンドになります。")
        }
    }

    @ViewBuilder
    private var searchSection: some View {
        if account.isSignedIn {
            Section {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                    TextField("ユーザーIDの一部", text: $query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.asciiCapable)
                        .submitLabel(.search)
                        .accessibilityLabel("探すユーザーID")
                    if runner.isWorking { ProgressView() }
                }
                if let results {
                    if results.isEmpty { Text("見つかりませんでした").foregroundStyle(.secondary) }
                    ForEach(results) { resultRow($0) }
                }
            } header: {
                Text("ユーザーIDで探す")
            } footer: {
                Text("3 文字以上で探せます。見つかるのは、検索に出ることを選んだ人だけです。相手が承認すると、フレンドになります。")
            }
            // 打ち終わるのを待って探す。1 文字ごとには通信しない
            .task(id: query) {
                results = nil
                guard UserID.query(query).count >= UserID.minimumQuery, (try? await Task.sleep(for: .milliseconds(500))) != nil else { return }
                await search()
            }
        } else {
            AccountSection(runner: runner)
        }
    }

    private func resultRow(_ user: FoundUser) -> some View {
        HStack {
            PersonRow(name: user.name, card: friends.cards[user.id], detail: "@\(user.handle)")
            Spacer()
            if friends.friends.contains(where: { $0.id == user.id }) {
                Text("フレンド").foregroundStyle(.secondary)
            } else if friends.sentRequests.contains(where: { $0.id == user.id }) {
                Text("申請中").foregroundStyle(.secondary)
            } else {
                Button("申請") { runner.run { try await request(user) } }
                    .buttonStyle(.borderedProminent)
                    .accessibilityLabel("\(user.name)さんに申請")
            }
        }
    }

    private func search() async {
        let asked = query
        do {
            let found = try await friends.search(asked)
            guard asked == query, !Task.isCancelled else { return }
            results = found
            await friends.loadCards(for: found.map(\.id))
        } catch {
            if !Task.isCancelled { runner.errorMessage = userMessage(for: error) }
        }
    }

    private func request(_ user: FoundUser) async throws {
        do {
            try await friends.request(user)
        } catch FriendError.refused {
            throw FriendError.cannotRequest
        }
    }
}

/// 自分のコードを、QR かリンクで渡す
struct InviteView: View {
    let profile: Profile

    @Environment(FriendStore.self) private var friends
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    AvatarView(name: profile.name, icon: friends.myCard.icon, size: 72)
                    VStack(spacing: 2) {
                        Text(profile.name).font(.title3.bold())
                        if let handle = profile.handle { Text("@\(handle)").font(.subheadline).foregroundStyle(.secondary) }
                    }
                    if let qr = QRCode.image(for: ShareCode.friendLink(for: profile.code)) {
                        Image(uiImage: qr)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 200, height: 200)
                            .padding(20)
                            .background(.white, in: .rect(cornerRadius: 24))
                            .accessibilityLabel("フレンドになるための QR コード")
                    }
                    Text(ShareCode.display(profile.code))
                        .font(.system(.title2, design: .monospaced, weight: .bold))
                        .textSelection(.enabled)
                        .accessibilityIdentifier("friend-code")
                    Text("相手に、iPhone のカメラで読んでもらってください。\nはなれているときは、リンクを送れます。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    ShareLink(item: message) {
                        Label("リンクを送る", systemImage: "square.and.arrow.up").bold().frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
                    Text("コードを知っている人は、あなたをフレンドに追加して箱を届けられます。信頼できる人だけに渡してください。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(28)
            }
            .frame(maxWidth: .infinity)
            .background(Color.paper)
            .navigationTitle("友だちを招待")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("閉じる", systemImage: "xmark", role: .close) { dismiss() } }
            }
        }
        .preferredColorScheme(.light)
    }

    private var message: String {
        """
        「おくりばこ」でフレンドになりましょう🎁
        アプリの「フレンド」でコード \(ShareCode.display(profile.code)) を入力してください
        \(ShareCode.friendLink(for: profile.code).absoluteString)
        """
    }
}

/// 相手のページ
struct FriendDetailView: View {
    let friend: Friend
    var onGift: (Friend) -> Void

    @Environment(FriendStore.self) private var friends
    @Environment(BoxStore.self) private var boxes
    @Environment(\.dismiss) private var dismiss
    @State private var runner = ActionRunner()
    @State private var isRemoving = false

    private var giftCount: Int { boxes.boxes.count { $0.deliveredTo?.contains(friend.id) == true } }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 10) {
                    AvatarView(name: friend.name, icon: friends.cards[friend.id]?.icon, size: 104)
                    Text(friend.name).font(.title2.bold())
                    if let bio = friends.cards[friend.id]?.bio { Text(bio).foregroundStyle(.secondary).multilineTextAlignment(.center) }
                    Button { onGift(friend) } label: { Label("箱を作って贈る", systemImage: "gift.fill").bold().foregroundStyle(.white).padding(.horizontal, 12) }
                        .buttonStyle(.glassProminent)
                        .controlSize(.large)
                        .padding(.top, 10)
                    if giftCount > 0 { Text("これまでに \(giftCount) 個贈りました").font(.footnote).foregroundStyle(.secondary) }
                }
                .frame(maxWidth: .infinity)
            }
            .listRowBackground(Color.clear)
            Section {
                Button("フレンドから外す", role: .destructive) { isRemoving = true }.disabled(runner.isWorking)
            }
            .confirmationDialog("\(friend.name)さんを外しますか？", isPresented: $isRemoving, titleVisibility: .visible) {
                Button("外す", role: .destructive) {
                    runner.run {
                        try await friends.remove(friend)
                        dismiss()
                    }
                }
            } message: {
                Text("この相手からは、フレンドとして箱が届かなくなります。相手のほうから追加し直すこともできません。")
            }
        }
        .navigationTitle(friend.name)
        .navigationBarTitleDisplayMode(.inline)
        .warmForm()
        .errorAlert(runner)
    }
}

/// 登録したあとの、プロフィールの編集
struct ProfileEditView: View {
    @Environment(FriendStore.self) private var friends
    @Environment(\.dismiss) private var dismiss
    @State private var runner = ActionRunner()
    @State private var isLeaving = false

    var body: some View {
        ProfileEditor(runner: runner, onSaved: { dismiss() }) {} footer: {
            if friends.profile != nil {
                Section { Button("フレンド機能をやめる", role: .destructive) { isLeaving = true }.disabled(runner.isWorking) }
                    .confirmationDialog("フレンド機能をやめますか？", isPresented: $isLeaving, titleVisibility: .visible) {
                        Button("やめて情報を消す", role: .destructive) {
                            runner.run {
                                try await friends.leave()
                                dismiss()
                            }
                        }
                    } message: {
                        Text("プロフィール、コード、フレンドの一覧をサーバーから消します。届いた箱と、送った箱は残ります。")
                    }
            }
        }
        .navigationTitle("プロフィール")
        .navigationBarTitleDisplayMode(.inline)
        .errorAlert(runner)
    }
}
