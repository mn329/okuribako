import Photos
import SwiftUI

/// 開けたあとの手紙を、1 枚の画像にして写真アプリに残す
enum LetterImage {
    private static let width = 390.0
    /// これより長い辺は描けない端末があるので、長い手紙は少し粗くする
    static let maxPixels = 8000.0

    @MainActor
    static func render(box: Box, photo: UIImage?, memories: [UIImage]) throws -> UIImage {
        let renderer = ImageRenderer(content: LetterSheet(box: box, photo: photo, memories: memories).frame(width: width))
        renderer.isOpaque = true
        renderer.scale = 1
        guard let height = renderer.uiImage?.size.height else { throw LetterImageError.unrenderable }
        renderer.scale = min(3, maxPixels / height)
        guard let image = renderer.uiImage else { throw LetterImageError.unrenderable }
        return image
    }

    /// 追加だけの許可を使う。ほかの写真は見ない
    static func save(_ image: UIImage) async throws {
        guard let jpeg = image.jpegData(compressionQuality: 0.92) else { throw LetterImageError.unrenderable }
        guard await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized else { throw LetterImageError.notAllowed }
        // 写真アプリのスレッドで呼ばれるので、MainActor から切り離す
        try await PHPhotoLibrary.shared().performChanges { @Sendable in
            PHAssetCreationRequest.forAsset().addResource(with: .photo, data: jpeg, options: nil)
        }
    }
}

/// 画像にするときの 1 枚。便箋のまわりに余白と演出をつける
private struct LetterSheet: View {
    let box: Box
    let photo: UIImage?
    let memories: [UIImage]

    private var style: LetterStyle { box.letter ?? LetterStyle() }

    var body: some View {
        LetterPage(box: box, photo: photo, memories: memories, revealed: true, onSelectMemory: { _ in })
            .padding(20)
            .background {
                // 止まった絵では文字が隠れたままになるので、演出は文字の下に敷く
                style.paper.color.overlay { EffectFrame(effect: style.effect, isOnLight: !style.paper.isDark, elapsed: 8) }
            }
            .clipShape(.rect(cornerRadius: 36))
            .padding(20)
            .background(style.paper.desk)
            .foregroundStyle(style.paper.ink)
            .environment(\.colorScheme, style.paper.isDark ? .dark : .light)
    }
}
