import CoreImage
import Testing
import UIKit
@testable import Okuribako

struct QRCodeTests {
    /// 読み取った結果で、フレンドの追加画面が開く
    @Test func scansBackToTheInvitation() throws {
        let small = try #require(QRCode.image(for: ShareCode.friendLink(for: "K7QM3XPA"))?.cgImage)
        // 画面と同じように、余白を付けて拡大する
        let image = CIImage(cgImage: small).samplingNearest().transformed(by: .init(scaleX: 10, y: 10))
        let padded = image.composited(over: CIImage(color: .white).cropped(to: image.extent.insetBy(dx: -60, dy: -60)))
        let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: nil)
        let text = try #require((detector?.features(in: padded).first as? CIQRCodeFeature)?.messageString)
        #expect(ShareCode.friendCode(from: try #require(URL(string: text))) == "K7QM3XPA")
    }
}
