import SwiftUI

struct SendBoxView: View {
    let box: Box
    /// 一番上に出す相手
    var recipient: Friend?

    @Environment(BoxStore.self) private var store
    @Environment(FriendStore.self) private var friends
    @Environment(\.dismiss) private var dismiss
    @State private var code: String?
    @State private var file: BoxFileTransfer?
    @State private var isSending = false
    /// 届けている途中のフレンド
    @State private var delivering: Friend.ID?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                if friends.isAvailable { friendSection }
                if store.canDeliverByCode { codeSection }
                fileSection
            }
            .navigationTitle("「\(box.title)」を送る")
            .navigationBarTitleDisplayMode(.inline)
            .warmForm()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("閉じる", systemImage: "xmark", role: .close) { dismiss() }
                }
            }
        }
        .preferredColorScheme(.light)
        .presentationDetents([.medium, .large])
        .task {
            code = box.shareCode
            do { file = BoxFileTransfer(title: box.title, data: try store.exportFile(box)) } catch { errorMessage = userMessage(for: error) }
            // 送っている途中で閉じて、開き直したとき
            if store.isSending(box) { await send() }
            try? await friends.refresh()
            await friends.loadCards(for: friends.friends.map(\.id))
        }
        .alert("うまくいきませんでした", isPresented: Binding(presenting: $errorMessage)) {} message: {
            Text(errorMessage ?? "")
        }
    }

    private var delivered: [Friend.ID] { store.boxes.first { $0.id == box.id }?.deliveredTo ?? [] }

    private var candidates: [Friend] {
        friends.friends.filter { $0.id == recipient?.id } + friends.friends.filter { $0.id != recipient?.id }
    }

    private var friendSection: some View {
        Section {
            ForEach(candidates) { friend in
                let isDelivered = delivered.contains(friend.id)
                Button { Task { await deliver(to: friend) } } label: {
                    HStack {
                        PersonRow(name: friend.name, card: friends.cards[friend.id])
                        Spacer()
                        if delivering == friend.id {
                            ProgressView()
                        } else if isDelivered {
                            Label("届けました", systemImage: "checkmark").font(.subheadline).foregroundStyle(.secondary)
                        } else {
                            Text("届ける").bold(friend.id == recipient?.id)
                        }
                    }
                }
                .disabled(isDelivered || delivering != nil || isSending)
                .accessibilityIdentifier("deliver-\(friend.name)")
            }
            NavigationLink { AddFriendView() } label: {
                Label("フレンドを追加", systemImage: "person.badge.plus")
            }
        } header: {
            Text("フレンド")
        } footer: {
            Text("相手の「とどいた」に並びます。相手のアプリが閉じていると、通知が遅れることがあります。")
        }
    }

    private var codeSection: some View {
        Section {
            if let code {
                Text(ShareCode.display(code))
                    .font(.system(.largeTitle, design: .monospaced, weight: .bold))
                    .frame(maxWidth: .infinity)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("share-code")
                ShareLink(item: message(code: code)) {
                    Label("コードを共有", systemImage: "square.and.arrow.up")
                }
            } else {
                Button {
                    Task { await send() }
                } label: {
                    HStack {
                        Label("コードで送る", systemImage: "paperplane.fill")
                        if isSending { Spacer(); ProgressView() }
                    }
                }
                .disabled(isSending || delivering != nil)
            }
        } header: {
            Text("コード")
        } footer: {
            Text("メッセージと写真がサーバー（Firebase）に保存されます。中身は、開ける日まで相手に渡されません。")
        }
    }

    private var fileSection: some View {
        Section {
            if let file {
                ShareLink(item: file, preview: SharePreview(box.title, image: Image(systemName: "gift.fill"))) {
                    Label("ファイルで送る", systemImage: "doc.fill")
                }
            }
        } header: {
            Text("ファイル")
        } footer: {
            Text("AirDrop などで送れます。ファイルには中身が含まれます。開ける日より前に見られる可能性があります。")
        }
    }

    private func message(code: String) -> String {
        """
        おくりばこが届きました🎁
        アプリの「受け取る」でコード \(ShareCode.display(code)) を入力してください
        \(ShareCode.link(for: code).absoluteString)
        """
    }

    private func deliver(to friend: Friend) async {
        delivering = friend.id
        defer { delivering = nil }
        do {
            try await friends.deliver(box, to: friend, from: store)
        } catch {
            errorMessage = userMessage(for: error)
        }
        // 知らせられなくても、箱が送れていればコードで渡せる
        code = store.boxes.first { $0.id == box.id }?.shareCode
    }

    private func send() async {
        isSending = true
        defer { isSending = false }
        do {
            let sent = try await store.send(box)
            withAnimation { code = sent }
        } catch {
            errorMessage = userMessage(for: error)
        }
    }
}

/// 送る画面から進む、フレンドの追加。終わったら戻る
private struct AddFriendView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View { AddFriendForm { dismiss() } }
}
