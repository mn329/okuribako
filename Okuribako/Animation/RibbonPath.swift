import simd

/// リボン 1 本の、中心線の形。長さを保ったまま箱の表面に沿って動かし、途中で切れて見えないようにする
enum RibbonPath {
    typealias Point = SIMD3<Float>

    static let samples = 96
    static let untieDuration: Float = 0.85
    static let slipStart: Float = 0.8
    /// すべてのリボンが床に落ちきる時刻
    static let end: Float = 1.8

    static let lidHalf: Float = 0.92
    static let lidTop: Float = 0.79
    static let floor: Float = -0.64
    private static let lidHeight: Float = 0.3
    /// 表面から少し浮かせる。帯の折れ目が箱にめり込まないように
    private static let gap: Float = 0.014

    /// 1 本の帯。position は中心線、across は帯の幅の向き
    struct Strand {
        var positions: [Point] = []
        var across: [Point] = []
    }

    /// 輪がほどけた割合。長押し中から、少しだけ引っぱられる
    static func untied(at time: Float, hold: Float) -> Float {
        let start = 0.1 * hold
        return start + (1 - start) * smooth(time / untieDuration)
    }

    /// 滑り落ちた割合。だんだん速くなる
    static func slipped(at time: Float) -> Float {
        let t = clamp((time - slipStart) / (end - slipStart))
        return t * t
    }

    /// 左右の帯。箱の下から上がってきて結び目を通り、反対側の手前に端が出ている。
    /// 輪がほどけると端が伸び、最後は帯ごと外側へ滑り落ちる
    static func arm(side: Float, untied: Float, slipped: Float) -> Strand {
        let out = side * Float.pi / 2, tail = -side * 0.75
        let tailLength = 0.7 + 0.45 * untied
        let slide = slipped * (tailLength + armLength)
        return strand(from: -tailLength, to: armLength, slide: slide, start: tail, end: out, lift: 0.012 + 0.004 * side) { q in
            // 端は、結び目の下から少し浮いて出る
            q < 0 ? 0.09 * exp(3 * q) * (1 - slipped) : 0
        } round: {
            0.04 + 0.5 * smooth(slipped * 3)
        }
    }

    /// 前後に渡した帯。端が箱の下にあるので、ゆるんだら 1 本のまま手前に落ちる
    static func band(slipped: Float) -> Strand {
        strand(from: -armLength, to: armLength, slide: slipped * 2 * armLength, start: .pi, end: 0, lift: 0) { _ in 0 } round: { 0 }
    }

    /// 結び目から出て戻る輪。ほどけるにつれて結び目に吸い込まれる
    static func loop(side: Float, untied: Float) -> Strand {
        let size = 1 - untied, length = 0.78 * size, height = 0.4 * pow(size, 0.7)
        let lean = simd_quatf(angle: side * 0.42 * (0.4 + 0.6 * size), axis: [0, 0, 1])
        var strand = Strand()
        for index in 0..<samples {
            let angle = 2 * Float.pi * Float(index) / Float(samples - 1)
            let flat = Point(side * length / 2 * (1 - cos(angle)), height / 2 * sin(angle), 0)
            strand.positions.append(lean.act(flat) + [0, lidTop + 0.09, 0])
            strand.across.append([0, 0, 1])
        }
        return strand
    }

    // MARK: -

    /// 結び目から、ふた・側面を通って床まで
    static let armLength = lidHalf + gap + lidTop - floor

    private static func strand(
        from: Float, to: Float, slide: Float, start: Float, end: Float, lift: Float,
        raise: (Float) -> Float, round: () -> Float
    ) -> Strand {
        var strand = Strand()
        let radius = round()
        for index in 0..<samples {
            let q = from + (to - from) * Float(index) / Float(samples - 1) + slide
            var point: Point
            if abs(q) < radius {
                // 引かれて張るときに、中央の折れ目を丸める
                let t = (q + radius) / (2 * radius)
                let a = drape(radius, angle: start, lift: lift), b = drape(radius, angle: end, lift: lift)
                point = (1 - t) * (1 - t) * a + 2 * t * (1 - t) * Point(0, lidTop + gap + lift, 0) + t * t * b
            } else {
                point = q < 0 ? drape(-q, angle: start, lift: lift) : drape(q, angle: end, lift: lift)
            }
            point.y += raise(q)
            strand.positions.append(point)
            let mix = radius > 0 ? smooth((q + radius) / (2 * radius)) : (q < 0 ? 0 : 1)
            let travel = -direction(start) * (1 - mix) + direction(end) * mix
            strand.across.append(normalize(cross([0, 1, 0], travel)))
        }
        return strand
    }

    private static func direction(_ angle: Float) -> Point { [sin(angle), 0, cos(angle)] }

    /// 中央から distance だけ、箱の表面に沿って進んだところ。余った分は床にたまる
    private static func drape(_ distance: Float, angle: Float, lift: Float) -> Point {
        let out = direction(angle), side = Point(out.z, 0, -out.x)
        let edge = (lidHalf + gap) / max(abs(out.x), abs(out.z)), top = lidTop + gap + lift
        if distance <= edge { return out * distance + [0, top, 0] }
        let down = distance - edge, height = top - floor - gap
        // 胴はふたより少し細い
        let inset = 0.05 * smooth((down - lidHeight - 0.05) / 0.2)
        if down <= height { return out * (edge - inset) + [0, top - down, 0] }
        let rest = down - height, settled = 1 - exp(-1.6 * rest)
        return out * (edge - inset + 0.45 * settled) + side * (0.24 * sin(4.5 * rest) * settled)
            + [0, floor + gap + 0.05 * (1 - cos(7 * rest)) * settled, 0]
    }

    private static func clamp(_ t: Float) -> Float { min(1, max(0, t)) }
    private static func smooth(_ t: Float) -> Float { let t = clamp(t); return t * t * (3 - 2 * t) }
}
