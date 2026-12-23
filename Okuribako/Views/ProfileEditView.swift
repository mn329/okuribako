import SwiftUI

/// プロフィール設定。まだログインしていなければ、先にログインしてもらう
struct ProfileEditView: View {
    /// 保存したか、前の登録が戻った
    var onFinished: () -> Void = {}

    @Environment(AccountStore.self) private var account
    @Environment(FriendStore.self) private var friends
    @Environment(\.dismiss) private var dismiss
    @State private var runner = ActionRunner()

    var body: some View {
        Group {
            if account.isSignedIn { ProfileEditor(runner: runner, onSaved: finish) } else { signIn }
        }
        .navigationTitle("プロフィール設定")
        .navigationBarTitleDisplayMode(.inline)
        .errorAlert(runner)
    }

    private var signIn: some View {
        Form {
            Section {
                SignInButtons(runner: runner) { if account.profile != nil { finish() } }
                if runner.isWorking { ProgressView().frame(maxWidth: .infinity) }
            } header: {
                Text("ログインして、プロフィールを作りましょう。")
                    .font(.subheadline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            } footer: {
                if friends.profile != nil { Text("いまの名前とフレンドは、引き継がれます。").frame(maxWidth: .infinity) }
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets())
        }
        .warmForm()
    }

    private func finish() {
        onFinished()
        dismiss()
    }
}

/// フレンドを使う前に、プロフィール設定へ案内する
struct ProfilePrompt<Action: View>: View {
    @ViewBuilder var action: Action

    var body: some View {
        ContentUnavailableView {
            Label("プロフィールを設定してください", systemImage: "person.crop.circle")
        } description: {
            Text("設定すると、フレンドに箱を届けられます。")
        } actions: {
            action.buttonStyle(.borderedProminent).controlSize(.large)
            Text("設定 ＞ プロフィール設定").font(.footnote).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Color.paper.ignoresSafeArea() }
    }
}
