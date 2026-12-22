import SwiftUI

@main
struct OkuribakoApp: App {
    @State private var store: BoxStore

    init() {
        let store = Self.makeStore()
        // 最初の描画より前に入れて、「まだ箱がありません」が一瞬見えるのを防ぐ
        store.seedIfNeeded()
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
                delivery: delivery
            )
        }
        #endif
        return BoxStore(
            persistence: BoxPersistence(directory: .applicationSupportDirectory),
            defaults: .standard,
            now: { .now },
            delivery: delivery
        )
    }
}
