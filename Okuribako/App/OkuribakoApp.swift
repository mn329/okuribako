import OSLog
import SwiftUI
import WidgetKit

@main
struct OkuribakoApp: App {
    @State private var store: BoxStore
    @State private var friends: FriendStore

    init() {
        let delivery = FirebaseBootstrap.start()
        let (persistence, defaults) = Self.storage()
        let store = BoxStore(
            persistence: persistence, defaults: defaults, now: { .now }, delivery: delivery, onChange: Self.updateWidget
        )
        // 最初の描画より前に入れて、「まだ箱がありません」が一瞬見えるのを防ぐ
        store.seedIfNeeded()
        // アプリを更新した直後など、まだ渡していないとき
        Self.updateWidget(store.boxes)
        _store = State(initialValue: store)
        _friends = State(initialValue: FriendStore(service: delivery, defaults: defaults))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(friends)
        }
    }

    private static func storage() -> (BoxPersistence, UserDefaults) {
        #if DEBUG
        // UI テストは、毎回まっさらな保存先で始める
        if let name = ProcessInfo.processInfo.environment["OKURIBAKO_TEST_STORE"] {
            return (BoxPersistence(directory: .temporaryDirectory.appending(path: name)), UserDefaults(suiteName: name)!)
        }
        #endif
        return (BoxPersistence(directory: .applicationSupportDirectory), .standard)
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
