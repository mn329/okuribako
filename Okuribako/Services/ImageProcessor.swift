import Foundation

struct ProcessedPhoto: Sendable {
    var full: Data
    var thumb: Data
}

enum ImageProcessorError: Error, Equatable {
    case unreadable
}

enum ImageProcessor {
    @concurrent static func process(_ data: Data) async throws -> ProcessedPhoto {
        throw ImageProcessorError.unreadable
    }
}
