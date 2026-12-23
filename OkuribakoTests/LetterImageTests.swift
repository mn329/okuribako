import Testing
import UIKit
@testable import Okuribako

@MainActor
struct LetterImageTests {
    private func box(message: String, paper: LetterPaper = .night) -> Box {
        var box = makeBox(message: message)
        box.letter = LetterStyle(paper: paper, effect: .snow)
        return box
    }

    private func photo(_ color: UIColor) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { context in
            color.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        }
    }

    /// 画面に収まらない長さでも、最後まで 1 枚に入る
    @Test func longLettersAreNotCutOff() throws {
        let short = try LetterImage.render(box: box(message: "短い"), photo: nil, memories: [])
        let long = try LetterImage.render(box: box(message: String(repeating: "長い手紙です。\n", count: 60)), photo: nil, memories: [])
        #expect(short.size.width == long.size.width)
        #expect(long.size.height > short.size.height + 1000)
    }

    @Test func theLongestLetterStillRenders() throws {
        let image = try LetterImage.render(
            box: box(message: String(repeating: "あ\n", count: 1000)), photo: photo(.red), memories: Array(repeating: photo(.blue), count: 6)
        )
        // 端数の切り上げで、数画素だけ超えることがある
        #expect(try #require(image.cgImage).height <= Int(LetterImage.maxPixels) + 4)
    }

    /// 短い手紙でも、横長の切れ端にならない
    @Test func shortCardsKeepAPortraitShape() throws {
        let image = try LetterImage.render(box: box(message: ""), photo: nil, memories: [])
        #expect(image.size.height / image.size.width >= 1.24)
    }

    /// 写真は枚数に合わせて並べ、最後の段に 1 枚だけ余らせない
    @Test(arguments: [(1, [1]), (2, [2]), (3, [3]), (4, [2, 2]), (5, [2, 3]), (6, [3, 3])])
    func arrangesMemoriesInFullRows(count: Int, rows: [Int]) {
        #expect(SavedCard.rows(for: count).map(\.count) == rows)
        #expect(SavedCard.rows(for: count).flatMap { $0 } == Array(0..<count))
    }

    @Test func includesMemories() throws {
        let without = try LetterImage.render(box: box(message: "本文"), photo: photo(.red), memories: [])
        let with = try LetterImage.render(box: box(message: "本文"), photo: photo(.red), memories: [photo(.red), photo(.blue)])
        #expect(with.size.height > without.size.height + 100)
    }

    /// 最後の 1 文字を変えたら、画像も変わる（「…」で省かれていない）
    @Test(arguments: [1, 3, 5, 8, 12], [false, true])
    func theLastLineIsAlwaysVisible(lines: Int, hasPhoto: Bool) throws {
        let body = String(repeating: "笑顔いっぱいの一年になりますように。\n", count: lines)
        let images = try ["春", "秋"].map {
            try LetterImage.render(box: box(message: body + $0), photo: hasPhoto ? photo(.red) : nil, memories: []).pngData()
        }
        #expect(images[0] != images[1])
    }

    /// ストーリーズは、手紙の長さや写真の枚数によらず、全画面の縦長になる
    @Test(arguments: [0, 1, 40], [0, 2, 6])
    func storiesFillTheScreen(lines: Int, count: Int) throws {
        let image = try LetterImage.render(
            box: box(message: String(repeating: "笑顔いっぱいの一年になりますように。\n", count: lines)),
            photo: count > 0 ? photo(.red) : nil, memories: Array(repeating: photo(.blue), count: count), format: .story
        )
        #expect(image.cgImage?.width == 1080 && image.cgImage?.height == 1920)
        // 上下は Instagram の表示と重なるので、カードを置かない
        for y in [0.02, 0.10, 0.87, 0.98] {
            let desk = try pixel(of: image, x: 0.5, y: y)
            #expect(desk.red < 60 && desk.blue < 100 || desk.red > 200 && desk.green > 200, "背景か雪だけ（y=\(y)）")
        }
    }

    /// 前に作った別の形の画像を、上書きしない
    @Test func eachFormatHasItsOwnFile() throws {
        let image = try LetterImage.render(box: box(message: "本文"), photo: nil, memories: [], format: .story)
        #expect(try LetterImage.file(for: image, format: .story) != LetterImage.file(for: image, format: .card))
    }

    /// ほかのアプリに渡すファイルは、開き直しても同じ大きさの画像
    @Test func makesAFileToShare() throws {
        let image = try LetterImage.render(box: box(message: "本文"), photo: photo(.red), memories: [])
        let file = try LetterImage.file(for: image)
        let shared = try #require(UIImage(contentsOfFile: file.path))
        #expect(file.pathExtension == "jpg")
        #expect(shared.cgImage?.width == image.cgImage?.width && shared.cgImage?.height == image.cgImage?.height)
    }

    /// 便箋の色と、メインの写真が写っている
    @Test func looksLikeTheLetter() throws {
        let image = try LetterImage.render(box: box(message: "本文"), photo: photo(.red), memories: [])
        #expect(try pixel(of: image, x: 0.5, y: 0.2).red > 200)
        let desk = try pixel(of: image, x: 0.005, y: 0.5)
        #expect(desk.red < 40 && desk.blue < 80)
    }

    private func pixel(of image: UIImage, x: Double, y: Double) throws -> (red: UInt8, green: UInt8, blue: UInt8) {
        let source = try #require(image.cgImage)
        let point = CGRect(x: Double(source.width) * x, y: Double(source.height) * y, width: 1, height: 1).integral
        let crop = try #require(source.cropping(to: point))
        var bytes = [UInt8](repeating: 0, count: 4)
        let context = try #require(CGContext(
            data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(crop, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return (bytes[0], bytes[1], bytes[2])
    }
}
