import SwiftUI

/// 自分のコードを、QR かリンクで渡す
struct InviteView: View {
    let profile: Profile

    @Environment(FriendStore.self) private var friends

    var body: some View {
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
                Text("相手のおくりばこか、iPhone のカメラで読み取ってもらいましょう。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                ShareLink(item: message) {
                    Label("リンクを送る", systemImage: "square.and.arrow.up").bold().frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                Text("コードを知っている人は、あなたをフレンドに追加できます。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(28)
        }
        .frame(maxWidth: .infinity)
        .background(Color.paper)
        .navigationTitle("自分のQRコード")
        .navigationBarTitleDisplayMode(.inline)
        .preferredColorScheme(.light)
    }

    private var message: String {
        """
        「おくりばこ」でフレンドになりましょう🎁
        アプリの「フレンドを追加」でコード \(ShareCode.display(profile.code)) を入力してください
        \(ShareCode.friendLink(for: profile.code).absoluteString)
        """
    }
}
