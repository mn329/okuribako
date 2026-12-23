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
