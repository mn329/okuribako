import FirebaseCore
import FirebaseMessaging
import Observation
import OSLog
import UIKit
import UserNotifications

/// サーバーからの通知を受ける。設定ファイルが無いときとテストでは、何もしない
@MainActor
@Observable
final class PushReceiver: NSObject, UIApplicationDelegate {
    /// `firebase/functions/push.js` の `kind` と合わせる
    enum Kind: String { case box, request }

    /// 通知の宛先。Firebase が決める
    private(set) var token: String?
    /// 押された通知。画面を移したら nil に戻す
    var opened: Kind?
    /// 開いているあいだに届くと増える。すぐに取りに行く合図
    private(set) var arrivals = 0

    /// エミュレータは名前付きのアプリを使うので、ここでは nil になる
    static let logger = Logger(subsystem: "com.mn329.okuribako", category: "push")

    private var messaging: Messaging? { FirebaseApp.app() == nil ? nil : Messaging.messaging() }

    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // 閉じているときに押された通知も受け取れるように、起動の途中で決める
        UNUserNotificationCenter.current().delegate = self
        messaging?.delegate = self
        return true
    }

    /// フレンドに登録したあとで呼ぶ
    func start() {
        guard messaging != nil else { return }
        Self.logger.notice("通知に登録します")
        UIApplication.shared.registerForRemoteNotifications()
    }

    /// ログアウトしたあとで呼ぶ。前の人あての通知が、この端末に届かないようにする
    func stop() async {
        token = nil
        try? await messaging?.deleteToken()
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        guard let messaging else { return }
        messaging.apnsToken = deviceToken
        // 前と同じ宛先のときは、変わった知らせが来ない
        Task {
            do {
                token = try await messaging.token()
                Self.logger.notice("通知の宛先を受け取りました")
            } catch {
                Self.logger.error("通知の宛先を受け取れません: \(error, privacy: .public)")
            }
        }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        Self.logger.error("通知に登録できません: \(error, privacy: .public)")
    }
}

extension PushReceiver: MessagingDelegate {
    nonisolated func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        Task { @MainActor in token = fcmToken }
    }
}

extension PushReceiver: @preconcurrency UNUserNotificationCenterDelegate {
    /// 開いているあいだに届いた。箱は、取り込んだあとにアプリの中で知らせる
    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        arrivals += 1
        completionHandler(kind(of: notification) == .request ? [.banner, .sound] : [])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        opened = kind(of: response.notification)
        completionHandler()
    }

    /// 端末が自分で出した通知には `kind` が無い。どれも箱の知らせ
    private func kind(of notification: UNNotification) -> Kind {
        (notification.request.content.userInfo["kind"] as? String).flatMap(Kind.init) ?? .box
    }
}
