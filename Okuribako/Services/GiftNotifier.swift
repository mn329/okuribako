import BackgroundTasks
import Foundation
import UserNotifications

/// 閉じているあいだに届いた箱を知らせる。
/// ふだんはサーバーがすぐに知らせる（`PushReceiver`）。それが届かなかったときのために、
/// iOS がときどき起こしてくれるときに、自分でも見に行く
enum GiftNotifier {
    static let taskID = "com.mn329.okuribako.inbox"

    /// 同じ人から何個届いても、知らせるのは 1 回
    static func messages(from senders: [String]) -> [String] {
        var seen: Set<String> = []
        return senders.filter { seen.insert($0).inserted }.map { "\($0)さんからプレゼントが届きました" }
    }

    /// いつ起こすかは iOS が決める。早くても 15 分後
    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: taskID)
        request.earliestBeginDate = .now.addingTimeInterval(15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    /// 初めてのときだけ、iOS が確認を出す
    static func askPermission() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    static func status() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    static func notify(senders: [String]) async {
        // サーバーからの通知が残っていれば、同じことを 2 回言わない
        let shown = Set(await UNUserNotificationCenter.current().deliveredNotifications().map(\.request.content.title))
        for message in messages(from: senders) where !shown.contains(message) {
            let content = UNMutableNotificationContent()
            content.title = message
            content.body = "タップして確かめましょう"
            content.sound = .default
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        }
    }
}
