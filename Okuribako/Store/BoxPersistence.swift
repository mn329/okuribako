import Foundation

/// boxes.json と写真ファイルの読み書き
struct BoxPersistence: Sendable {
    let directory: URL

    private var index: JSONFile<[Box]> { JSONFile(url: directory.appending(path: "boxes.json"), usesISO8601Dates: true) }
    private var photosURL: URL { directory.appending(path: "Photos") }

    /// 今だけ読めないときは投げる（`JSONFile`）
    func load() throws -> [Box] { try index.load() ?? [] }

    func save(_ boxes: [Box]) throws { try index.save(boxes) }

    func writePhoto(_ photo: ProcessedPhoto, id: UUID) throws -> (photo: String, thumb: String) {
        try FileManager.default.createDirectory(at: photosURL, withIntermediateDirectories: true)
        let names = (photo: "\(id.uuidString).jpg", thumb: "\(id.uuidString)_thumb.jpg")
        try photo.full.write(to: photoURL(names.photo), options: .atomic)
        try photo.thumb.write(to: photoURL(names.thumb), options: .atomic)
        return names
    }

    func writeMemories(_ memories: [Data], id: UUID) throws -> [String] {
        try FileManager.default.createDirectory(at: photosURL, withIntermediateDirectories: true)
        return try memories.enumerated().map { index, jpeg in
            let name = "\(id.uuidString)_memory\(index).jpg"
            try jpeg.write(to: photoURL(name), options: .atomic)
            return name
        }
    }

    func photoURL(_ fileName: String) -> URL {
        photosURL.appending(path: fileName)
    }

    func deletePhotos(of box: Box) throws {
        for name in [box.photoFileName, box.thumbFileName].compactMap(\.self) + (box.memoryFileNames ?? []) {
            let url = photoURL(name)
            if FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.removeItem(at: url)
            }
        }
    }
}
