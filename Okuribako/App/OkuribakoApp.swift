import OSLog
import SwiftUI
import WidgetKit

@main
struct OkuribakoApp: App {
    @State private var store: BoxStore

    init() {
        let store = Self.makeStore()
        // 最初の描画より前に入れて、「まだ箱がありません」が一瞬見えるのを防ぐ
        store.seedIfNeeded()
        // アプリを更新した直後など、まだ渡していないとき
        Self.updateWidget(store.boxes)
        _store = State(initialValue: store)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
        }
    }

    private static func makeStore() -> BoxStore {
        let delivery = FirebaseBootstrap.start()
        #if DEBUG
        // UI テストは、毎回まっさらな保存先で始める
        if let name = ProcessInfo.processInfo.environment["OKURIBAKO_TEST_STORE"] {
            return BoxStore(
                persistence: BoxPersistence(directory: .temporaryDirectory.appending(path: name)),
                defaults: UserDefaults(suiteName: name)!,
                now: { .now },
                delivery: delivery,
                onChange: updateWidget
            )
        }
        #endif
        return BoxStore(
            persistence: BoxPersistence(directory: .applicationSupportDirectory),
            defaults: .standard,
            now: { .now },
            delivery: delivery,
            onChange: updateWidget
        )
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
