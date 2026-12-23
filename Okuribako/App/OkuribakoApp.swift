import OSLog
import SwiftUI
import WidgetKit

@main
struct OkuribakoApp: App {
    @UIApplicationDelegateAdaptor private var push: PushReceiver
    @State private var store: BoxStore
    @State private var friends: FriendStore
    @State private var account: AccountStore
    private let defaults: UserDefaults

    init() {
        let delivery = FirebaseBootstrap.start()
        let (directory, defaults) = Self.storage()
        let store = BoxStore(
            persistence: BoxPersistence(directory: directory), defaults: defaults, now: { .now }, delivery: delivery, onChange: Self.updateWidget
        )
        // 途中で閉じても、次に開いたときに続けて出す
        if !defaults.bool(forKey: "didSeed"), Self.showsOnboarding { defaults.set(true, forKey: Self.onboardingKey) }
        // 最初の描画より前に入れて、「まだ箱がありません」が一瞬見えるのを防ぐ
        store.seedIfNeeded()
        _store = State(initialValue: store)
        let friends = FriendStore(service: delivery, directory: directory)
        _friends = State(initialValue: friends)
        _account = State(initialValue: AccountStore(service: delivery.map(FirebaseAccount.init), friends: friends))
        self.defaults = defaults
    }

    var body: some Scene {
        WindowGroup {
            RootView(isOnboarding: defaults.bool(forKey: Self.onboardingKey)) { defaults.set(false, forKey: Self.onboardingKey) }
                .environment(store)
                .environment(friends)
                .environment(account)
                .environment(push)
                #if DEBUG
                .task {
                    // シミュレータは裏での起動に対応していないので、閉じた直後に同じ処理を動かして確かめる
                    guard Self.checksOnlyInBackground else { return }
                    for await _ in NotificationCenter.default.notifications(named: UIApplication.didEnterBackgroundNotification) {
                        let task = UIApplication.shared.beginBackgroundTask()
                        // 閉じた直後だと、iOS がまだ開いているとみなして通知を出さない
                        try? await Task.sleep(for: .seconds(2))
                        await checkInbox()
                        UIApplication.shared.endBackgroundTask(task)
                    }
                }
                #endif
        }
        .backgroundTask(.appRefresh(GiftNotifier.taskID)) { await checkInbox() }
    }

    #if DEBUG
    static var checksOnlyInBackground: Bool { ProcessInfo.processInfo.environment["OKURIBAKO_BACKGROUND_CHECK"] != nil }
    #endif

    /// 閉じているあいだに iOS が起こしてくれたとき
    private func checkInbox() async {
        // 次の回を先に頼む。途中で止められても続くように
        GiftNotifier.schedule()
        if let senders = try? await friends.collect(into: store) { await GiftNotifier.notify(senders: senders) }
    }

    private static let onboardingKey = "isOnboarding"

    /// UI テストは、頼まれたときだけ初回の画面を出す
    private static var showsOnboarding: Bool {
        #if DEBUG
        let environment = ProcessInfo.processInfo.environment
        if environment["OKURIBAKO_TEST_STORE"] != nil { return environment["OKURIBAKO_ONBOARDING"] != nil }
        #endif
        return true
    }

    private static func storage() -> (URL, UserDefaults) {
        #if DEBUG
        // UI テストは、毎回まっさらな保存先で始める
        if let name = ProcessInfo.processInfo.environment["OKURIBAKO_TEST_STORE"] {
            return (.temporaryDirectory.appending(path: name), UserDefaults(suiteName: name)!)
        }
        #endif
        return (.applicationSupportDirectory, .standard)
    }

    private static func updateWidget(_ boxes: [Box]) {
        do {
            try WidgetSnapshot(boxes: boxes).save()
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            Logger(subsystem: "com.mn329.okuribako", category: "widget").error("ウィジェットに渡せません: \(error)")
        }
    }
}
