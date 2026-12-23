import SwiftUI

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
