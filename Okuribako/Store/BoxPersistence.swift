import Foundation

/// boxes.json と写真ファイルの読み書き
struct BoxPersistence: Sendable {
    let directory: URL

    private var indexURL: URL { directory.appending(path: "boxes.json") }
    private var photosURL: URL { directory.appending(path: "Photos") }

    func load() throws -> [Box] {
        guard FileManager.default.fileExists(atPath: indexURL.path) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([Box].self, from: Data(contentsOf: indexURL))
    }

    func save(_ boxes: [Box]) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(boxes).write(to: indexURL, options: .atomic)
    }

    /// 読めなくなった一覧を、上書きせずに退避する
    func setAsideUnreadableIndex() throws {
        let backup = directory.appending(path: "boxes.corrupt.json")
        try? FileManager.default.removeItem(at: backup)
        try FileManager.default.moveItem(at: indexURL, to: backup)
    }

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
