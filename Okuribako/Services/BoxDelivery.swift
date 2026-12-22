import Foundation

/// 箱を相手に届ける手段。写真の置き場所などの違いはこの裏に隠す
protocol BoxDelivery: Sendable {
    func send(_ box: Box, content: BoxContent) async throws -> String
    func receive(code: String) async throws -> Box
    func fetchContent(for box: Box) async throws -> BoxContent
    func delete(code: String) async throws
}

enum DeliveryError: Error, Equatable {
    case unavailable, notFound, notYetOpen, offline, tooLarge, notOwner
}
