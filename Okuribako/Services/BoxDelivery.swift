import Foundation

/// 箱を相手に届ける手段。写真の置き場所などの違いはこの裏に隠す
protocol BoxDelivery: Sendable {
    /// `code` の場所に箱を置く。同じ送り主が同じコードで送り直しても、箱は 1 つのまま。
    /// 他の人が使っているコードなら `DeliveryError.codeTaken`
    func send(_ box: Box, content: BoxContent, code: String) async throws
    func receive(code: String) async throws -> Box
    func fetchContent(for box: Box) async throws -> BoxContent
    func delete(code: String) async throws
    func report(_ target: ReportTarget, reason: ReportReason) async throws
}

enum DeliveryError: Error, Equatable {
    case unavailable, notFound, notYetOpen, offline, tooLarge, notOwner, codeTaken, sending
}

extension BoxContent {
    /// Firestore の 1 ドキュメントは 1MiB まで。項目名などの分も見込んで、少し手前で止める
    static let maxPayloadSize = 1_000_000

    /// 写真を Base64 にしたときの、おおよそのドキュメントの大きさ
    var payloadSize: Int {
        message.utf8.count + ((photoJPEG?.count ?? 0) + 2) / 3 * 4 + 1000
    }
}
