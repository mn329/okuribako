import Foundation

enum OkuribakoFileError: Error, Equatable {
    case unreadable, unsupportedVersion
}

/// `.okuribako` ファイルの中身（JSON）
struct OkuribakoFile: Codable, Sendable {
    static let currentSchemaVersion = 2

    /// 2 で思い出の写真と 5 つの色を加えた。使っていなければ 1 のままにして、古いアプリでも開けるようにする
    var schemaVersion: Int
    var id: UUID
    var title: String
    var message: String
    var openDate: Date
    var color: BoxColor
    var photoJPEG: Data?
    var memories: [Data]?
    /// 読めなくても箱は開けられるので、版は上げない
    var letter: LetterStyle?

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, id, title, message, openDate, color, letter
        case photoJPEG = "photoBase64"
        case memories = "memoriesBase64"
    }

    init(box: Box, photoJPEG: Data?, memories: [Data] = []) {
        schemaVersion = memories.isEmpty && !box.color.isNew ? 1 : 2
        id = box.id
        title = box.title
        message = box.message
        openDate = box.openDate
        color = box.color
        letter = box.letter
        self.photoJPEG = photoJPEG
        self.memories = memories.isEmpty ? nil : memories
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }

    static func decode(_ data: Data) throws -> OkuribakoFile {
        struct Header: Decodable { var schemaVersion: Int }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        // 新しい形式は項目が違う可能性があるので、版だけを先に読む
        guard let header = try? decoder.decode(Header.self, from: data) else { throw OkuribakoFileError.unreadable }
        guard header.schemaVersion <= currentSchemaVersion else { throw OkuribakoFileError.unsupportedVersion }
        do {
            return try decoder.decode(OkuribakoFile.self, from: data)
        } catch {
            throw OkuribakoFileError.unreadable
        }
    }
}
