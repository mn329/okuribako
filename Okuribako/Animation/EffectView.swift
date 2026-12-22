import SwiftUI

/// 雪や花びらを、画面の上に重ねて舞わせる
struct EffectView: View {
    let effect: OpeningEffect
    /// 明るい便箋の上では、白い雪が見えないので色を変える
    let isOnLight: Bool
    /// 途中の様子から始めたいときの秒数
    var head: TimeInterval = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date.now
    @State private var isFinished = false

    var body: some View {
        if effect != .none && !reduceMotion {
            let field = EffectField(effect: effect)
            TimelineView(.animation(paused: isFinished)) { timeline in
                let elapsed = timeline.date.timeIntervalSince(start) + head
                EffectFrame(effect: effect, isOnLight: isOnLight, elapsed: elapsed)
                    .onChange(of: elapsed >= field.duration) { _, finished in isFinished = finished }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// ある瞬間の演出
struct EffectFrame: View {
    let effect: OpeningEffect
    let isOnLight: Bool
    let elapsed: TimeInterval

    var body: some View {
        Canvas { context, size in
            // 小さい見本では、文字が隠れないように減らす
            let isSmall = size.height < 300
            for particle in EffectField(effect: effect).particles(at: elapsed) where !isSmall || particle.id.isMultiple(of: 3) {
                draw(particle, in: context, size: size)
            }
        }
    }

    private func draw(_ particle: EffectField.Particle, in context: GraphicsContext, size: CGSize) {
        var context = context
        context.translateBy(x: particle.x * size.width, y: particle.y * size.height)
        context.rotate(by: .degrees(particle.angle))
        context.scaleBy(x: particle.scale, y: particle.scale)
        context.opacity = particle.opacity
        switch effect {
        case .none: break
        case .snow:
            let color = isOnLight ? Color(hex: 0xA9CBEA) : .white
            if particle.variant.isMultiple(of: 3) {
                draw("snowflake", size: 20, color: color, in: context)
            } else {
                // ふちをぼかした、やわらかい粒
                context.fill(circle(6), with: .radialGradient(Gradient(colors: [color, color, color.opacity(0)]), center: .zero, startRadius: 0, endRadius: 6))
            }
        case .petals:
            var petal = Path()
            petal.move(to: CGPoint(x: 0, y: 9))
            petal.addCurve(to: CGPoint(x: -2, y: -9), control1: CGPoint(x: -10, y: 3), control2: CGPoint(x: -8, y: -7))
            petal.addLine(to: CGPoint(x: 0, y: -6))
            petal.addLine(to: CGPoint(x: 2, y: -9))
            petal.addCurve(to: CGPoint(x: 0, y: 9), control1: CGPoint(x: 8, y: -7), control2: CGPoint(x: 10, y: 3))
            context.fill(petal, with: .color(Color(hex: particle.variant.isMultiple(of: 2) ? 0xFFB3C9 : 0xF792B1)))
        case .confetti:
            let colors: [UInt32] = [0xFF4D6D, 0xF5BD3A, 0x2FCF85, 0x4F7DFF, 0x9B5CFF, 0xFF9147]
            // 裏返りながら落ちる紙
            context.scaleBy(x: 1, y: cos(particle.angle / 40))
            context.fill(Path(CGRect(x: -4, y: -7, width: 8, height: 14)), with: .color(Color(hex: colors[particle.variant % colors.count])))
        case .hearts:
            draw("heart.fill", size: 22, color: Color(hex: particle.variant.isMultiple(of: 2) ? 0xFF6B8B : 0xF7A1B8), in: context)
        case .sparkles:
            draw("sparkle", size: 22, color: Color(hex: 0xF2B632), in: context)
        }
    }

    private func circle(_ radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2))
    }

    private func draw(_ symbol: String, size: Double, color: Color, in context: GraphicsContext) {
        var image = context.resolve(Image(systemName: symbol))
        image.shading = .color(color)
        context.draw(image, in: CGRect(x: -size / 2, y: -size / 2, width: size, height: size))
    }
}
