import AuthenticationServices
import SwiftUI

/// 名前・アカウント・ユーザー ID と、チュートリアルの見直し
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.authorizationController) private var authorizationController
    @Environment(FriendStore.self) private var friends
    @Environment(AccountStore.self) private var account
    @State private var runner = ActionRunner()
    @State private var isDeleting = false
    @State private var isShowingTutorial = false

    var body: some View {
        NavigationStack {
            Form {
                if account.isAvailable {
                    NameSection(runner: runner)
                    AccountSection(runner: runner)
                    if account.isSignedIn && friends.profile != nil { UserIDSection(runner: runner) }
                }
                Section { Button("チュートリアルを見る", systemImage: "questionmark.circle") { isShowingTutorial = true } }
                if account.isSignedIn { deleteSection }
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("閉じる", systemImage: "xmark", role: .close) { dismiss() }
                }
            }
            .errorAlert(runner)
        }
        .preferredColorScheme(.dark)
        .fullScreenCover(isPresented: $isShowingTutorial) { TutorialView { isShowingTutorial = false } }
    }

    private var deleteSection: some View {
        Section {
            Button("アカウントを削除", role: .destructive) { isDeleting = true }.disabled(runner.isWorking)
        }
        .confirmationDialog("アカウントを削除しますか？", isPresented: $isDeleting, titleVisibility: .visible) {
            Button("本人確認をして削除", role: .destructive) { delete() }
        } message: {
            Text("名前、ユーザーID、フレンド、ログイン情報をサーバーから消します。元に戻せません。\n送った箱はサーバーに残り、あとから消せなくなります。消したい箱は、先に一覧から削除してください。")
        }
    }

    private func delete() {
        runner.run {
            guard
                let provider = account.provider,
                let token = try await SignInFlow.token(for: provider, apple: authorizationController)
            else { return }
            try await account.delete(confirmedBy: token)
        }
    }
}
