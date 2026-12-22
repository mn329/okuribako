import Foundation

/// ウィジェットに渡す情報。中身が画面に出ないよう、メッセージと写真は含めない
struct WidgetSnapshot: Codable, Equatable {
    struct Item: Codable, Equatable {
        var id: UUID
        var title: String
        var color: BoxColor
        var openDate: Date
        var isReceived: Bool
    }

    static let appGroup = "group.com.mn329.okuribako"

    var items: [Item]

    init(boxes: [Box]) {
        items = boxes.filter { $0.openedAt == nil }.map {
            Item(id: $0.id, title: $0.title, color: $0.color, openDate: $0.openDate, isReceived: $0.origin == .received)
        }
    }

    /// 開けられる箱があればそれを、無ければ次に開く箱を選ぶ
    func next(at now: Date) -> Item? {
        let today = Calendar.current.startOfDay(for: now)
        return items
            // つくった箱は相手が開けるものなので、その日を過ぎたら出さない
            .filter { $0.isReceived || $0.openDate >= today }
            .min { $0.openDate < $1.openDate }
    }

    // MARK: - 受け渡し

    private static var fileURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?.appending(path: "widget.json")
    }

    static func load() -> WidgetSnapshot {
        guard let url = fileURL, let data = try? Data(contentsOf: url),
              let snapshot = try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
        else { return WidgetSnapshot(boxes: []) }
        return snapshot
    }

    func save() throws {
        guard let url = Self.fileURL else { return }
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
    }
}

/// ウィジェットから箱を開くときのリンク
enum BoxLink {
    static func url(for id: UUID) -> URL { URL(string: "okuribako://box/\(id.uuidString)")! }

    static func id(from url: URL) -> UUID? {
        guard url.scheme == "okuribako", url.host() == "box" else { return nil }
        return UUID(uuidString: url.lastPathComponent)
    }
}
