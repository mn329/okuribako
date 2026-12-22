import SwiftUI

/// 開いた箱から、思い出の写真が 1 枚ずつ浮かび上がる
struct MemoryCloud: View {
    let images: [UIImage]
    /// 浮かび始めてからの秒数
    let elapsed: TimeInterval
    /// 0 → 1 で、奥へ下がって消える
    let recede: Double

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                ForEach(images.indices, id: \.self) { index in
                    let flight = MemoryFlight.at(elapsed, index: index)
                    MemoryPrint(image: images[index])
                        .frame(width: size.width * 0.36)
                        .shadow(color: .black.opacity(0.35), radius: 14, y: 10)
                        .rotationEffect(.degrees(flight.angle))
                        .scaleEffect(flight.scale * (1 - recede * 0.3))
                        .position(x: size.width * (0.5 + flight.x), y: size.height * (0.5 + flight.y - recede * 0.03))
                        .opacity(flight.opacity)
                }
            }
            .blur(radius: recede * 14)
            .opacity(1 - recede)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 白いふちの写真
struct MemoryPrint: View {
    let image: UIImage

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay { Image(uiImage: image).resizable().scaledToFill() }
            .clipped()
            .padding(6)
            .padding(.bottom, 14)
            .background(Color(hex: 0xFFFDF8))
            .clipShape(.rect(cornerRadius: 5))
    }
}

/// 写真 1 枚の軌道。位置は画面の中心からの割合
struct MemoryFlight: Equatable {
    var x: Double, y: Double, angle: Double, scale: Double, opacity: Double

    static let interval: TimeInterval = 0.5
    private static let duration: TimeInterval = 1.6
    /// 箱の口
    private static let origin = (x: 0.0, y: -0.02)

    /// 落ち着く場所。奥の写真ほど小さく、手前ほど大きい
    private static let slots: [(x: Double, y: Double, angle: Double, scale: Double)] = [
        (-0.27, -0.24, -8, 0.95), (0.27, -0.27, 7, 0.9), (-0.28, 0.06, 6, 1.0),
        (0.28, 0.03, -6, 1.04), (0.0, -0.33, -3, 0.84), (0.01, -0.11, 4, 1.1),
    ]

    static func at(_ elapsed: TimeInterval, index: Int) -> MemoryFlight {
        let slot = slots[index % slots.count]
        let time = elapsed - Double(index) * interval
        let progress = min(1, max(0, time / duration))
        let rise = 1 - pow(1 - progress, 3)
        // 横へは少し遅れて広がるので、まっすぐ上がってから漂うように見える
        let spread = progress * progress * (3 - 2 * progress)
        let drift = Double(index) * 1.7 + elapsed
        return MemoryFlight(
            x: origin.x + (slot.x - origin.x) * spread + sin(drift * 0.9) * 0.012 * progress,
            y: origin.y + (slot.y - origin.y) * rise + cos(drift * 1.1) * 0.007 * progress,
            angle: slot.angle * spread + sin(drift * 0.8) * 2 * progress,
            scale: 0.15 + (slot.scale - 0.15) * rise,
            opacity: min(1, max(0, time / 0.25))
        )
    }
}
