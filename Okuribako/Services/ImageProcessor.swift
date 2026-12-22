import CoreGraphics
import Foundation
import ImageIO
import OSLog
import UniformTypeIdentifiers

struct ProcessedPhoto: Sendable {
    var full: Data
    var thumb: Data
}

enum ImageProcessorError: Error, Equatable {
    case unreadable
}

/// 写真を縮小し、位置情報などのメタデータを落とした JPEG にする
enum ImageProcessor {
    /// Firestore の 1 ドキュメント 1MiB に、Base64 にしても収まる大きさ
    static let maxFullBytes = 500_000

    private static let logger = Logger(subsystem: "com.mn329.okuribako", category: "image")

    @concurrent static func process(_ data: Data) async throws -> ProcessedPhoto {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { throw ImageProcessorError.unreadable }
        let full = try fullImage(from: source)
        let thumb = try jpeg(resized(source, maxPixel: 400), quality: 0.8)
        let before = describe(source)
        let after = CGImageSourceCreateWithData(full as CFData, nil).map(describe) ?? "?"
        logger.info("\(before, privacy: .public) \(data.count) bytes -> \(after, privacy: .public) \(full.count) bytes, thumb \(thumb.count) bytes")
        return ProcessedPhoto(full: full, thumb: thumb)
    }

    /// まず画質、足りなければ大きさを段階的に下げる
    private static func fullImage(from source: CGImageSource) throws -> Data {
        var smallest = Data()
        for maxPixel in [1600, 1280, 1024, 800] {
            let image = try resized(source, maxPixel: maxPixel)
            for quality in maxPixel == 1600 ? [0.8, 0.7, 0.6] : [0.6] {
                smallest = try jpeg(image, quality: quality)
                if smallest.count <= maxFullBytes { return smallest }
            }
        }
        return smallest
    }

    private static func resized(_ source: CGImageSource, maxPixel: Int) throws -> CGImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw ImageProcessorError.unreadable
        }
        return image
    }

    /// 画素だけを書き出すので、元の EXIF / GPS は引き継がれない
    private static func jpeg(_ image: CGImage, quality: Double) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw ImageProcessorError.unreadable
        }
        let options: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: quality,
            kCGImageDestinationOptimizeColorForSharing: true,
        ]
        CGImageDestinationAddImage(destination, image, options as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw ImageProcessorError.unreadable }
        return data as Data
    }

    private static func describe(_ source: CGImageSource) -> String {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let width = properties?[kCGImagePropertyPixelWidth] as? Int ?? 0
        let height = properties?[kCGImagePropertyPixelHeight] as? Int ?? 0
        return "\(width)x\(height)"
    }
}
