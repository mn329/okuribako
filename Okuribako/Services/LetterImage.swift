import Photos
import SwiftUI

/// 開けた箱を、1 枚の画像にして写真アプリに残す
enum LetterImage {
    private static let width = 390.0
    /// これより長い辺は描けない端末があるので、長い手紙は少し粗くする
    static let maxPixels = 8000.0

    /// Instagram のストーリーズにそのまま載る、縦長の 1 枚（1080×1920）。縮めると読めないほど長い手紙だけは、縦に伸ばす
    @MainActor
    static func render(box: Box, photo: UIImage?, memories: [UIImage]) throws -> UIImage {
        var best: (card: StoryCard, scale: Double)?
        for scale in [1, 0.9, 0.8, 0.7, StoryCard.minScale] where best == nil {
            let card = StoryCard(box: box, photo: photo, memories: memories, width: StoryCard.cardWidth / scale)
            guard let height = ImageRenderer(content: card.card).uiImage?.size.height else { throw LetterImageError.unrenderable }
            if height * scale <= StoryCard.maxCardHeight { best = (card, scale) }
        }
        if let (card, scale) = best {
            let renderer = ImageRenderer(content: card.page(scale: scale))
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
    static func file(for image: UIImage) throws -> URL {
        guard let jpeg = image.jpegData(compressionQuality: 0.92) else { throw LetterImageError.unrenderable }
        let url = FileManager.default.temporaryDirectory.appending(path: "okuribako-card.jpg")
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
