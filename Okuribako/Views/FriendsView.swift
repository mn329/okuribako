import SwiftUI

/// フレンドと申請の一覧。自分のプロフィールは設定に、フレンドになる方法は `AddFriendForm` にまとめる
struct FriendsView: View {
    /// リンクから開いたときの、相手のコード
    @Binding var invitation: String?
    /// この人に贈る箱を作り始める
    var onGift: (Friend) -> Void
    var onSetUpProfile: () -> Void

    @Environment(FriendStore.self) private var friends
    @Environment(AccountStore.self) private var account
    @State private var runner = ActionRunner()
    @State private var isAdding = false
    @State private var path: [Friend] = []
    @State private var code = ""

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if account.profile != nil {
                    Form {
                        if !friends.requests.isEmpty { requestSection }
                        listSection
                        if !friends.sentRequests.isEmpty { waitingSection }
                    }
                    .warmForm()
                } else {
                    ProfilePrompt { Button("プロフィール設定へ", action: onSetUpProfile) }
                }
            }
            .navigationTitle("フレンド")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if account.profile != nil {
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
        .onChange(of: invitation, initial: true) { openInvitation() }
        .onChange(of: account.profile == nil) { _, hasLeft in
            // 前の人のフレンドのページを残さない
            if hasLeft { path = [] } else { openInvitation() }
        }
        // 相手が追加してくれた分を出す。通信できなければ、前の一覧のまま
        .task(id: account.profile == nil) { try? await reload() }
        .refreshable { await runner.perform { try await reload() } }
        .errorAlert(runner)
    }

    /// ログインか登録がまだなら、終わってから出す
    private func openInvitation() {
        guard let invitation, account.profile != nil else { return }
        code = ShareCode.display(invitation)
        self.invitation = nil
        isAdding = true
    }

    private func reload() async throws {
        try await friends.refresh()
        await friends.loadCards(for: (friends.friends + friends.requests + friends.sentRequests).map(\.id))
    }

    private var requestSection: some View {
        Section {
            ForEach(friends.requests) { person in
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        PersonRow(name: person.name, card: friends.cards[person.id])
                        Spacer()
                        PersonMenu(person: person, runner: runner)
                    }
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
            Text("心当たりのない人は、断るか、右の「…」からブロックできます。相手に通知は届きません。")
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
                    Button("フレンドを追加") { isAdding = true }.buttonStyle(.borderedProminent)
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
