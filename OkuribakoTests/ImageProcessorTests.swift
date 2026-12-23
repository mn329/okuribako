import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import Okuribako

struct ImageProcessorTests {
    @Test func shrinksRotatesAndStripsLocation() async throws {
        let source = try makePhoto(width: 4000, height: 3000, orientation: 6, latitude: 35.68)
        #expect(try info(source).hasGPS, "テスト用の写真に位置情報が入っていること")

        let result = try await ImageProcessor.process(source)
        let full = try info(result.full)
        let thumb = try info(result.thumb)

        #expect(max(full.width, full.height) <= 1600)
        #expect(max(thumb.width, thumb.height) == 400)
        #expect(full.height > full.width, "向きが補正されていること")
        #expect(!full.hasGPS)
        #expect(!thumb.hasGPS)
        #expect(full.orientation == 1)
        #expect(result.full.count <= 500_000)
    }

    @Test func keepsFullResolutionWhenItFits() async throws {
        let source = try makePhoto(width: 3200, height: 2400, noise: false)
        let full = try info(try await ImageProcessor.process(source).full)
        #expect(full.width == 1600)
        #expect(full.height == 1200)
    }

    @Test func doesNotEnlargeSmallPhotos() async throws {
        let source = try makePhoto(width: 300, height: 200, noise: false)
        let full = try info(try await ImageProcessor.process(source).full)
        #expect(full.width == 300)
    }

    @Test func memoriesAreSmallAndKeepOnlyTheDate() async throws {
        let source = try makePhoto(width: 4000, height: 3000, orientation: 6, latitude: 35.68, takenAt: "2019:08:03 12:34:56")
        let memory = try await ImageProcessor.processMemory(source)
        let image = try info(memory.jpeg)
        #expect(memory.jpeg.count <= 150_000)
        #expect(image.height > image.width)
        #expect(!image.hasGPS)
        let day = Calendar.current.dateComponents([.year, .month, .day], from: try #require(memory.takenAt))
        #expect(day == DateComponents(year: 2019, month: 8, day: 3))
    }

    @Test func iconsFitInAProfile() async throws {
        let icon = try await ImageProcessor.processIcon(try makePhoto(width: 3000, height: 2000, latitude: 35))
        #expect(icon.count <= ImageProcessor.maxIconBytes)
        #expect(try info(icon).width <= 360)
        await #expect(throws: ImageProcessorError.unreadable) { try await ImageProcessor.processIcon(Data([0])) }
    }

    @Test func memoryWithoutADateIsStillAccepted() async throws {
        let memory = try await ImageProcessor.processMemory(try makePhoto(width: 300, height: 200, noise: false))
        #expect(memory.takenAt == nil)
        await #expect(throws: ImageProcessorError.unreadable) { try await ImageProcessor.processMemory(Data([0])) }
    }

    @Test func memoriesFloatFromTheOldest() {
        let day = { Date(timeIntervalSince1970: $0 * 86400) }
        let memories = [
            ProcessedMemory(jpeg: Data([1]), takenAt: nil), ProcessedMemory(jpeg: Data([2]), takenAt: day(20)),
            ProcessedMemory(jpeg: Data([3]), takenAt: nil), ProcessedMemory(jpeg: Data([4]), takenAt: day(10)),
        ]
        // 日付の無い写真は、選んだ順で後ろに置く
        #expect(memories.inFloatingOrder(by: \.takenAt).map { $0.jpeg.first } == [4, 2, 1, 3])
    }

    @Test func rejectsNonImageData() async {
        await #expect(throws: ImageProcessorError.unreadable) { try await ImageProcessor.process(Data([0])) }
    }
}

private struct ImageInfo {
    var width: Int, height: Int, orientation: Int, hasGPS: Bool
}

private func info(_ data: Data) throws -> ImageInfo {
    let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
    let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    return ImageInfo(
        width: properties[kCGImagePropertyPixelWidth] as? Int ?? 0,
        height: properties[kCGImagePropertyPixelHeight] as? Int ?? 0,
        orientation: properties[kCGImagePropertyOrientation] as? Int ?? 1,
        hasGPS: properties[kCGImagePropertyGPSDictionary] != nil
    )
}

/// 圧縮しにくいノイズ画像（写真より厳しい条件）か、単色の画像を作る
private func makePhoto(width: Int, height: Int, orientation: Int = 1, latitude: Double? = nil, takenAt: String? = nil, noise: Bool = true) throws -> Data {
    let context = try #require(CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ))
    if noise {
        arc4random_buf(context.data!, width * height * 4)
    } else {
        context.setFillColor(CGColor(srgbRed: 0.8, green: 0.2, blue: 0.3, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    }
    let data = NSMutableData()
    let destination = try #require(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
    var properties: [CFString: Any] = [kCGImagePropertyOrientation: orientation, kCGImageDestinationLossyCompressionQuality: 0.9]
    if let latitude {
        properties[kCGImagePropertyGPSDictionary] = [
            kCGImagePropertyGPSLatitude: latitude, kCGImagePropertyGPSLatitudeRef: "N",
            kCGImagePropertyGPSLongitude: 139.76, kCGImagePropertyGPSLongitudeRef: "E",
        ] as [CFString: Any]
    }
    if let takenAt {
        properties[kCGImagePropertyExifDictionary] = [kCGImagePropertyExifDateTimeOriginal: takenAt] as [CFString: Any]
    }
    CGImageDestinationAddImage(destination, try #require(context.makeImage()), properties as CFDictionary)
    #expect(CGImageDestinationFinalize(destination))
    return data as Data
}
