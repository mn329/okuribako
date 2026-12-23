import SwiftUI

/// フレンドになる方法をまとめた画面。ID で探す、自分のコードを見せる、相手のコードを入力する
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
    @State private var unblocking: FoundUser?
    @State private var isScanning = false
    @State private var scannedCode: String?
    /// 読み取った相手。名前を確かめてから追加する
    @State private var scanned: Friend?

    init(code: String = "", onAdded: @escaping () -> Void) {
        _input = State(initialValue: code)
        startsWithCode = !code.isEmpty
        self.onAdded = onAdded
    }

    private var code: String? { ShareCode.normalize(input) }

    var body: some View {
        Group {
            if account.profile == nil {
                ProfilePrompt { NavigationLink("プロフィール設定へ") { ProfileEditView() } }
            } else {
                Form {
                    if startsWithCode {
                        codeSection
                        searchSection
                        inviteSection
                    } else {
                        searchSection
                        inviteSection
                        codeSection
                    }
                }
                .warmForm()
            }
        }
        .navigationTitle("フレンドを追加")
        .navigationBarTitleDisplayMode(.inline)
        .errorAlert(runner)
        .alert("ブロックを解除しますか？", isPresented: Binding(presenting: $unblocking), presenting: unblocking) { user in
            Button("キャンセル", role: .cancel) {}
            Button("解除して申請") { runner.run { try await request(user) } }
        } message: { user in
            Text("\(user.name)さんにフレンド申請を送ります。相手からも、また申請や箱が届くようになります。")
        }
        .fullScreenCover(isPresented: $isScanning, onDismiss: lookUpScanned) { QRScannerView { scannedCode = $0 } }
        .alert("\(scanned?.name ?? "")さんをフレンドに追加しますか？", isPresented: Binding(presenting: $scanned)) {
            Button("キャンセル", role: .cancel) {}
            Button("追加") { [scannedCode] in
                guard let scannedCode else { return }
                runner.run {
                    try await friends.add(code: scannedCode)
                    onAdded()
                }
            }
        }
        .preferredColorScheme(.light)
    }

    private func lookUpScanned() {
        guard let scannedCode else { return }
        runner.run { scanned = try await friends.find(code: scannedCode) }
    }

    @ViewBuilder
    private var inviteSection: some View {
        if let profile = account.profile {
            Section {
                Button {
                    scannedCode = nil
                    isScanning = true
                } label: {
                    Label("QRコードを読み取る", systemImage: "qrcode.viewfinder")
                }
                .foregroundStyle(.primary)
                .disabled(runner.isWorking)
                NavigationLink { InviteView(profile: profile) } label: { Label("自分のQRコードを見せる", systemImage: "qrcode") }
            } footer: {
                Text("そばにいる人は、QRコードを読み取るとすぐに追加できます。")
            }
        }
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
            Text("相手のコードを入力")
        } footer: {
            Text("相手のQRコードの下にある 8 桁のコードです。")
        }
    }

    private var searchSection: some View {
        Section {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                TextField("ユーザーID", text: $query)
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
            Text("3 文字以上で検索。相手が承認するとフレンドになります。")
        }
        // 打ち終わるのを待って探す。1 文字ごとには通信しない
        .task(id: query) {
            results = nil
            guard UserID.query(query).count >= UserID.minimumQuery, (try? await Task.sleep(for: .milliseconds(500))) != nil else { return }
            await search()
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
            } else if friends.isBlocked(user.id) {
                Button("ブロック中") { unblocking = user }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("\(user.name)さんのブロックを解除")
            } else {
                Button("申請") { runner.run { try await request(user) } }
                    .buttonStyle(.borderedProminent)
                    .accessibilityLabel("\(user.name)さんに申請")
            }
            if !friends.isBlocked(user.id) { PersonMenu(person: Friend(id: user.id, name: user.name), runner: runner) }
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
