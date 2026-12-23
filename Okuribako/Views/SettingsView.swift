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
            Text("フレンドからの箱と、フレンド申請をお知らせします。")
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

/// 自分のこと（プロフィールとアカウント）・通知と、使い方の見直し
struct SettingsView: View {
    @Binding var path: [SettingsPage]
    var onProfileSet: () -> Void

    @Environment(AccountStore.self) private var account
    @State private var runner = ActionRunner()
    @State private var isShowingTutorial = false

    var body: some View {
        NavigationStack(path: $path) {
            Form {
                if account.isAvailable { Section { ProfileCardRow() } }
                if account.isSignedIn { NotificationSection() }
                Section { Button("使い方を見る") { isShowingTutorial = true }.foregroundStyle(.primary) }
                LegalSection()
                if account.isSignedIn { AccountSection(runner: runner) }
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .warmForm()
            .errorAlert(runner)
            .navigationDestination(for: SettingsPage.self) { _ in ProfileEditView(onFinished: onProfileSet) }
        }
        .preferredColorScheme(.light)
        .fullScreenCover(isPresented: $isShowingTutorial) { TutorialView { isShowingTutorial = false } }
    }
}
