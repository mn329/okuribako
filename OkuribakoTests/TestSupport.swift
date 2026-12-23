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

    var index: URL { directory.appending(path: "boxes.json") }

    /// ロック中の端末のように、ファイルはあるのに読めなくする
    func setLocked(_ isLocked: Bool, _ file: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: isLocked ? 0 : 0o600], ofItemAtPath: file.path)
    }

    /// 壊れていて退避したファイルの中身
    func setAside(_ name: String) throws -> [Data] {
        try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("\(name)-unreadable-") }
            .map { try Data(contentsOf: $0) }.sorted { $0.count > $1.count }
    }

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
