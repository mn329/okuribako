import SwiftUI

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
