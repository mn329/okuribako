import Foundation
@testable import Okuribako

let tokyo: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
    return calendar
}()

func date(_ iso: String) -> Date {
    try! Date(iso, strategy: .iso8601)
}

func makeBox(
    title: String = "箱",
    message: String = "本文",
    openDate: Date = date("2026-12-25T00:00:00+09:00"),
    origin: BoxOrigin = .created
) -> Box {
    Box(title: title, message: message, openDate: openDate, color: .green, origin: origin, createdAt: date("2026-12-22T10:00:00+09:00"))
}

/// テストごとに独立した保存先
@MainActor
struct StoreFixture {
    let directory = FileManager.default.temporaryDirectory.appending(path: "store-\(UUID().uuidString)")
    let defaults = UserDefaults(suiteName: "test-\(UUID().uuidString)")!
    var persistence: BoxPersistence { BoxPersistence(directory: directory) }

    func makeStore(delivery: (any BoxDelivery)? = nil) -> BoxStore {
        BoxStore(
            persistence: persistence,
            defaults: defaults,
            now: { date("2026-12-22T10:00:00+09:00") },
            processPhoto: { ProcessedPhoto(full: $0, thumb: Data("thumb".utf8)) },
            processMemory: { ProcessedMemory(jpeg: $0) },
            delivery: delivery
        )
    }
}
