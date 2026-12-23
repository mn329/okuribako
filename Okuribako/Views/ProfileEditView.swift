import SwiftUI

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
