import FirebaseAuth
import FirebaseCore
import FirebaseFirestore
import Foundation

/// Firebase の準備。設定ファイルが無ければ nil を返し、アプリはファイル経由だけで動く
enum FirebaseBootstrap {
    /// 別アプリの設定ファイルを置き間違えても、そのプロジェクトにはつながない
    static func isUsable(plist: [String: Any]?, bundleID: String) -> Bool {
        plist?["BUNDLE_ID"] as? String == bundleID
    }

    @MainActor static func start() -> FirestoreDelivery? {
        #if DEBUG
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return nil }
        if ProcessInfo.processInfo.arguments.contains("-useFirebaseEmulator") { return emulator() }
        #endif
        guard
            let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
            isUsable(plist: NSDictionary(contentsOfFile: path) as? [String: Any], bundleID: Bundle.main.bundleIdentifier ?? "")
        else { return nil }
        FirebaseApp.configure()
        let firestore = Firestore.firestore()
        // 中身を端末のキャッシュに残さない
        let settings = firestore.settings
        settings.cacheSettings = MemoryCacheSettings()
        firestore.settings = settings
        return FirestoreDelivery(auth: Auth.auth(), firestore: firestore)
    }

    #if DEBUG
    /// 手元のエミュレータにつなぐ。`name` を変えると別の利用者になる
    @MainActor static func emulator(name: String = "emulator", authPort: Int = 9099, firestorePort: Int = 8080) -> FirestoreDelivery {
        let options = FirebaseOptions(googleAppID: "1:1234567890:ios:0123456789abcdef", gcmSenderID: "1234567890")
        options.projectID = "demo-okuribako"
        // 使われない値だが、形（A で始まる 39 文字）が違うと Firebase が落とす
        options.apiKey = "A" + String(repeating: "0", count: 38)
        FirebaseApp.configure(name: name, options: options)
        let app = FirebaseApp.app(name: name)!
        let auth = Auth.auth(app: app)
        auth.useEmulator(withHost: "127.0.0.1", port: authPort)
        // エミュレータは起動のたびに利用者を忘れるので、前回のログインは使えない
        // （2 台通しの確認で、同じ利用者のまま起動し直すときだけ残す）
        if ProcessInfo.processInfo.environment["OKURIBAKO_KEEP_LOGIN"] == nil { try? auth.signOut() }
        let firestore = Firestore.firestore(app: app)
        let settings = FirestoreSettings()
        settings.host = "127.0.0.1:\(firestorePort)"
        settings.isSSLEnabled = false
        settings.cacheSettings = MemoryCacheSettings()
        firestore.settings = settings
        return FirestoreDelivery(auth: auth, firestore: firestore)
    }
    #endif
}
