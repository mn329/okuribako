import Photos
import SwiftUI

/// 開けた箱を、1 枚の画像にして写真アプリに残す
enum LetterImage {
    enum Format: String, CaseIterable {
        /// 手紙の長さに合わせた 1 枚
        case card
        /// Instagram などのストーリーズに、そのまま全画面で載る縦長（1080×1920）
        case story
    }

    private static let width = 390.0
    /// これより長い辺は描けない端末があるので、長い手紙は少し粗くする
    static let maxPixels = 8000.0

    @MainActor
    static func render(box: Box, photo: UIImage?, memories: [UIImage], format: Format = .card) throws -> UIImage {
        if format == .story {
            let renderer = ImageRenderer(content: StoryCard(box: box, photo: photo, memories: memories))
            renderer.isOpaque = true
            renderer.scale = 3
            guard let image = renderer.uiImage else { throw LetterImageError.unrenderable }
            return image
        }
        let renderer = ImageRenderer(content: SavedCard(box: box, photo: photo, memories: memories).frame(width: width))
        renderer.isOpaque = true
        renderer.scale = 1
        guard let height = renderer.uiImage?.size.height else { throw LetterImageError.unrenderable }
        renderer.scale = min(3, maxPixels / height)
        guard let image = renderer.uiImage else { throw LetterImageError.unrenderable }
        return image
    }

    /// ほかのアプリに渡すためのファイル。前に作ったものは置き換える
    static func file(for image: UIImage, format: Format = .card) throws -> URL {
        guard let jpeg = image.jpegData(compressionQuality: 0.92) else { throw LetterImageError.unrenderable }
        let url = FileManager.default.temporaryDirectory.appending(path: "okuribako-\(format.rawValue).jpg")
        try jpeg.write(to: url, options: .atomic)
        return url
    }

    /// 追加だけの許可を使う。ほかの写真は見ない
    static func save(_ file: URL) async throws {
        guard await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized else { throw LetterImageError.notAllowed }
        // 写真アプリのスレッドで呼ばれるので、MainActor から切り離す
        try await PHPhotoLibrary.shared().performChanges { @Sendable in
            PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: file, options: nil)
        }
    }
}
