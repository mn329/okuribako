import SwiftUI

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
            .alert("\(friend.name)さんを外しますか？", isPresented: $isRemoving) {
                Button("キャンセル", role: .cancel) {}
                Button("外す", role: .destructive) {
                    runner.run {
                        try await friends.remove(friend)
                        dismiss()
                    }
                }
            } message: {
                Text("この相手から箱が届かなくなり、相手からは追加し直せません。")
            }
        }
        .navigationTitle(friend.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { PersonMenu(person: friend, runner: runner) { dismiss() } }
        .warmForm()
        .errorAlert(runner)
    }
}
