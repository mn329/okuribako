import Foundation

/// 雪や花びらの動き。経過時間だけで決まるので、途中の様子をそのまま計算できる
struct EffectField {
    struct Particle: Identifiable {
        let id: Int
        /// 画面に対する割合。上と左が 0
        var x: Double, y: Double
        var scale: Double
        var angle: Double
        var opacity: Double
        /// 色や形の選び分け
        var variant: Int
    }

    private struct Motion {
        var count: Int
        /// 1 回の長さ（秒）。粒ごとにこの範囲でばらつく
        var life: ClosedRange<Double>
        var sway: Double
        var spin: Double
        /// 雪のように落ちるなら 1、ハートのように昇るなら -1、その場で光るなら 0
        var direction: Int
    }

    let effect: OpeningEffect

    /// 新しい粒が出てくる長さ。ずっと動かし続けず、手紙を読むころには静かになる
    private static let emission: TimeInterval = 24
    private static let margin = 0.08

    /// すべて消えるまでの長さ
    var duration: TimeInterval { Self.emission + (motion?.life.upperBound ?? 0) }

    private var motion: Motion? {
        switch effect {
        case .none: nil
        case .snow: Motion(count: 64, life: 6...12, sway: 0.03, spin: 40, direction: 1)
        case .petals: Motion(count: 30, life: 6...10, sway: 0.09, spin: 260, direction: 1)
        case .confetti: Motion(count: 56, life: 3.5...6, sway: 0.03, spin: 720, direction: 1)
        case .hearts: Motion(count: 24, life: 5...9, sway: 0.04, spin: 0, direction: -1)
        case .sparkles: Motion(count: 34, life: 1.6...3.2, sway: 0, spin: 60, direction: 0)
        }
    }

    func particles(at elapsed: TimeInterval) -> [Particle] {
        guard let motion else { return [] }
        return (0..<motion.count).compactMap { particle($0, motion, at: elapsed) }
    }

    private func particle(_ index: Int, _ motion: Motion, at elapsed: TimeInterval) -> Particle? {
        let life = motion.life.lowerBound + (motion.life.upperBound - motion.life.lowerBound) * Self.random(index, 1)
        let local = elapsed - life * Self.random(index, 2)
        guard local > 0 else { return nil }
        let cycle = Int(local / life)
        guard elapsed - local + Double(cycle) * life < Self.emission else { return nil }
        let progress = local / life - Double(cycle)

        // 2 回目からは別の場所に出す
        let seed = index + cycle * 1000
        let sway = sin((progress * 2 + Self.random(seed, 4)) * 2 * .pi) * motion.sway
        let y = switch motion.direction {
        case 0: Self.random(seed, 5)
        case 1: progress * (1 + Self.margin * 2) - Self.margin
        default: 1 + Self.margin - progress * (1 + Self.margin * 2)
        }
        return Particle(
            id: seed, x: Self.random(seed, 3) + sway, y: y,
            scale: 0.5 + 0.7 * Self.random(seed, 6),
            angle: (Self.random(seed, 7) - 0.5) * 40 + motion.spin * progress * (seed.isMultiple(of: 2) ? 1 : -1),
            opacity: motion.direction == 0 ? sin(progress * .pi) : 1,
            variant: Int(Self.random(seed, 8) * 100)
        )
    }

    /// 0 以上 1 未満。同じ組み合わせなら、いつも同じ値
    private static func random(_ seed: Int, _ salt: Int) -> Double {
        let value = sin(Double(seed) * 12.9898 + Double(salt) * 78.233) * 43758.5453
        return value - value.rounded(.down)
    }
}
