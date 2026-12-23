import AuthenticationServices
import SwiftUI
import UserNotifications

/// 通知のオン・オフ。オフに戻すのと、一度断ったあとのオンは、iOS の設定でしかできない
private struct NotificationSection: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var status = UNAuthorizationStatus.notDetermined

    var body: some View {
        Section {
            Toggle("プレゼントが届いたら知らせる", isOn: Binding(get: { status == .authorized }, set: { _ in Task { await change() } }))
        } header: {
            Text("通知")
        } footer: {
            Text("アプリを閉じていても、フレンドからの箱をお知らせします。確認のタイミングは iOS が決めるため、遅れることがあります。アプリを上にスワイプして終了すると、次に開くまで届きません。")
        }
        .task(id: scenePhase) { status = await GiftNotifier.status() }
    }

    private func change() async {
        if status == .notDetermined {
            await GiftNotifier.askPermission()
            status = await GiftNotifier.status()
        } else if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
            openURL(url)
        }
    }
}

/// プロフィール・アカウント・通知と、チュートリアルの見直し
struct SettingsView: View {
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
                    Section("プロフィール") {
                        NavigationLink { ProfileEditView() } label: {
                            if let profile = friends.profile {
                                PersonRow(name: profile.name, card: friends.myCard, detail: profile.handle.map { "@\($0)" })
                            } else {
                                Label("プロフィールを作る", systemImage: "person.crop.circle.badge.plus")
                            }
                        }
                    }
                    AccountSection(runner: runner)
                }
                if account.isAvailable { NotificationSection() }
                Section { Button("チュートリアルを見る", systemImage: "questionmark.circle") { isShowingTutorial = true } }
                if account.isSignedIn { deleteSection }
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .warmForm()
            .errorAlert(runner)
        }
        .preferredColorScheme(.light)
        .fullScreenCover(isPresented: $isShowingTutorial) { TutorialView { isShowingTutorial = false } }
    }

    private var deleteSection: some View {
        Section {
            Button("アカウントを削除", role: .destructive) { isDeleting = true }.disabled(runner.isWorking)
        }
        .confirmationDialog("アカウントを削除しますか？", isPresented: $isDeleting, titleVisibility: .visible) {
            Button("本人確認をして削除", role: .destructive) { delete() }
        } message: {
            Text("プロフィール、ユーザーID、フレンド、ログイン情報をサーバーから消します。元に戻せません。\n送った箱はサーバーに残り、あとから消せなくなります。消したい箱は、先に一覧から削除してください。")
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
