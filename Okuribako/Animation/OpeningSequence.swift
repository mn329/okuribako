import Foundation
import Observation

enum OpeningPhase: Int, Comparable, Sendable {
    /// 待機 → ためる → リボンがほどける → 滑り落ちる → ふたが浮く → 開く → 思い出が浮かぶ（あれば） → 手紙が飛び出す → 読む
    case idle, charging, untie, slip, lift, hinge, memories, rise, read

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// 開封の進行。見た目を持たず、時刻だけで段階を決める
@MainActor
@Observable
final class OpeningSequence {
    static let holdDuration: TimeInterval = 1.2
    /// リボンがほどけて落ちきり、ふたが浮き始める
    static let liftStart: TimeInterval = 1.8

    /// 長押しが完了してから、手紙（または思い出）が出てくるまで
    private static let boxOpenedAt: TimeInterval = liftStart + 0.91
    /// 手紙の動きは、リボンが 0.95 秒でほどけていたときの時刻で作ってある
    private static let ribbonDelay: TimeInterval = liftStart - 0.95
    private static let letterDuration: TimeInterval = 1.8

    /// 長押しが完了してからの時刻
    private var timeline: [(start: TimeInterval, phase: OpeningPhase)] {
        var timeline: [(TimeInterval, OpeningPhase)] = [(0, .untie), (0.8, .slip), (Self.liftStart, .lift), (Self.liftStart + 0.26, .hinge)]
        if memoryCount > 0 { timeline.append((Self.boxOpenedAt, .memories)) }
        let rise = Self.boxOpenedAt + memoryDuration
        return timeline + [(rise, .rise), (rise + Self.letterDuration, .read)]
    }

    /// 0.5 秒おきに浮かび、最後の 1 枚を見せてから手紙に移る
    private var memoryDuration: TimeInterval { memoryCount > 0 ? 1 + 0.5 * Double(memoryCount) : 0 }

    private(set) var phase = OpeningPhase.idle
    private(set) var holdProgress = 0.0
    /// 長押しが完了してからの秒数
    private(set) var elapsed: TimeInterval = 0

    /// 浮かぶ写真の枚数。0 なら、思い出の段階は無い
    var memoryCount = 0
    /// 手紙から見た時刻。思い出の分だけ遅れる
    var letterElapsed: TimeInterval { elapsed - memoryDuration - Self.ribbonDelay }
    /// 思い出が浮かび始めてからの秒数
    var memoryElapsed: TimeInterval { max(0, (skippedAt ?? elapsed) - Self.boxOpenedAt) }

    @ObservationIgnored private var pressedAt: TimeInterval?
    @ObservationIgnored private var openedAt: TimeInterval?
    /// 思い出を飛ばしたときの `elapsed`
    private var skippedAt: TimeInterval?

    /// 時間を進める必要があるか
    var isRunning: Bool { phase != .idle && phase != .read }

    func press(at time: TimeInterval) {
        guard phase == .idle else { return }
        pressedAt = time
        phase = .charging
    }

    func release() {
        guard phase == .charging else { return }
        pressedAt = nil
        phase = .idle
        holdProgress = 0
    }

    /// 長押しできない人向け。ためとリボンを省く
    func replay(at time: TimeInterval) {
        guard phase <= .charging else { return }
        pressedAt = nil
        holdProgress = 1
        openedAt = time - Self.liftStart
        elapsed = Self.liftStart
        phase = .lift
    }

    /// 思い出の途中で、手紙に移る。写真はその場から消えていく
    func skipMemories(at time: TimeInterval) {
        guard phase == .memories else { return }
        skippedAt = elapsed
        elapsed = Self.boxOpenedAt + memoryDuration
        openedAt = time - elapsed
        phase = .rise
    }

    /// 動きを省いて、手紙を読む状態にする
    func finish() {
        holdProgress = 1
        phase = .read
        elapsed = timeline.last!.start
    }

    func tick(at time: TimeInterval) {
        if let pressedAt, openedAt == nil {
            holdProgress = min(1, max(0, (time - pressedAt) / Self.holdDuration))
            // 1.2 - 0 などの丸め誤差で 1 フレーム遅れないようにする
            if holdProgress > 0.9999 {
                holdProgress = 1
                openedAt = time
                phase = .untie
            }
            return
        }
        guard let openedAt, isRunning else { return }
        elapsed = time - openedAt
        if let next = timeline.last(where: { $0.start <= elapsed + 1e-6 })?.phase, next > phase { phase = next }
    }
}
