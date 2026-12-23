import CoreGraphics
import Foundation
import ImageIO
import OSLog
import UniformTypeIdentifiers

struct ProcessedPhoto: Sendable {
    var full: Data
    var thumb: Data
}

/// 思い出の写真
struct ProcessedMemory: Sendable, Equatable {
    var jpeg: Data
    var takenAt: Date?
}

extension Array {
    /// 撮った日の古い順。日付の無い写真は、選んだ順で後ろに置く
    func inFloatingOrder(by takenAt: (Element) -> Date?) -> [Element] {
        let dated = filter { takenAt($0) != nil }.sorted { takenAt($0)! < takenAt($1)! }
        return dated + filter { takenAt($0) == nil }
    }
}

enum ImageProcessorError: Error, Equatable {
    case unreadable
}

/// 手紙を画像にして残すときの失敗
enum LetterImageError: Error {
    case unrenderable, notAllowed
}

/// 写真を縮小し、位置情報などのメタデータを落とした JPEG にする
enum ImageProcessor {
    /// Firestore の 1 ドキュメント 1MiB に、Base64 にしても収まる大きさ
    static let maxFullBytes = 500_000
    /// 6 枚あっても、手紙と一度に送れる大きさ
    static let maxMemoryBytes = 150_000
    /// ルールの上限（60KB）より小さく
    static let maxIconBytes = 50_000

    private static let logger = Logger(subsystem: "com.mn329.okuribako", category: "image")

    @concurrent static func process(_ data: Data) async throws -> ProcessedPhoto {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { throw ImageProcessorError.unreadable }
        // まず画質、足りなければ大きさを段階的に下げる
        let full = try shrink(source, to: maxFullBytes, steps: [(1600, [0.8, 0.7, 0.6]), (1280, [0.6]), (1024, [0.6]), (800, [0.6])])
        let thumb = try jpeg(resized(source, maxPixel: 400), quality: 0.8)
        let before = describe(source)
        let after = CGImageSourceCreateWithData(full as CFData, nil).map(describe) ?? "?"
        logger.info("\(before, privacy: .public) \(data.count) bytes -> \(after, privacy: .public) \(full.count) bytes, thumb \(thumb.count) bytes")
        return ProcessedPhoto(full: full, thumb: thumb)
    }

    /// プロフィールの丸い写真
    @concurrent static func processIcon(_ data: Data) async throws -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { throw ImageProcessorError.unreadable }
        return try shrink(source, to: maxIconBytes, steps: [(360, [0.7, 0.5]), (256, [0.5]), (200, [0.4])])
    }

    @concurrent static func processMemory(_ data: Data) async throws -> ProcessedMemory {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { throw ImageProcessorError.unreadable }
        let jpeg = try shrink(source, to: maxMemoryBytes, steps: [(1000, [0.75, 0.6]), (800, [0.6]), (640, [0.5]), (480, [0.4])])
        logger.info("memory \(describe(source), privacy: .public) \(data.count) bytes -> \(jpeg.count) bytes")
        return ProcessedMemory(jpeg: jpeg, takenAt: takenAt(source))
    }

    private static func shrink(_ source: CGImageSource, to limit: Int, steps: [(maxPixel: Int, qualities: [Double])]) throws -> Data {
        var smallest = Data()
        for step in steps {
            let image = try resized(source, maxPixel: step.maxPixel)
            for quality in step.qualities {
                smallest = try jpeg(image, quality: quality)
                if smallest.count <= limit { return smallest }
            }
        }
        return smallest
    }

    private static func takenAt(_ source: CGImageSource) -> Date? {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let exif = properties?[kCGImagePropertyExifDictionary] as? [CFString: Any]
        guard let text = exif?[kCGImagePropertyExifDateTimeOriginal] as? String else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter.date(from: text)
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
