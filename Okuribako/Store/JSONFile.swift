import Foundation

/// 端末に残す JSON ファイル。壊れたファイルも、今だけ読めないファイルも、失わないように扱う
struct JSONFile<Value: Codable>: Sendable {
    let url: URL
    var usesISO8601Dates = false

    /// まだ無ければ nil。壊れていれば、別の名前で残してから nil。
    /// ロック中などで今だけ読めないときは投げる。そのまま保存すると中身を失うので、読めるまで書かないこと
    func load() throws -> Value? {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
        let decoder = JSONDecoder()
        if usesISO8601Dates { decoder.dateDecodingStrategy = .iso8601 }
        do {
            return try decoder.decode(Value.self, from: data)
        } catch {
            let name = url.deletingPathExtension().lastPathComponent
            try FileManager.default.moveItem(at: url, to: url.deletingLastPathComponent().appending(path: "\(name)-unreadable-\(UUID().uuidString).json"))
            return nil
        }
    }

    func save(_ value: Value) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        if usesISO8601Dates { encoder.dateEncodingStrategy = .iso8601 }
        try encoder.encode(value).write(to: url, options: .atomic)
    }
}
