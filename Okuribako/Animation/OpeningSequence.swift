import Foundation
import Observation

enum OpeningPhase: Int, Comparable, Sendable {
    /// 待機 → ためる → リボンがほどける → 滑り落ちる → ふたが浮く → 開く → 手紙が飛び出す → 読む
    case idle, charging, untie, slip, lift, hinge, rise, read

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// 開封の進行。見た目を持たず、時刻だけで段階を決める
@MainActor
@Observable
final class OpeningSequence {
    static let holdDuration: TimeInterval = 1.2

    /// 長押しが完了してからの時刻
    private static let timeline: [(start: TimeInterval, phase: OpeningPhase)] = [
        (0, .untie), (0.45, .slip), (0.95, .lift), (1.21, .hinge), (1.86, .rise), (3.66, .read),
    ]

    private(set) var phase = OpeningPhase.idle
    private(set) var holdProgress = 0.0
    /// 長押しが完了してからの秒数
    private(set) var elapsed: TimeInterval = 0

    @ObservationIgnored private var pressedAt: TimeInterval?
    @ObservationIgnored private var openedAt: TimeInterval?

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

    /// 2 回目以降と、長押しできない人向け。ためとリボンを省く
    func replay(at time: TimeInterval) {
        guard phase <= .charging else { return }
        pressedAt = nil
        holdProgress = 1
        openedAt = time - 0.95
        elapsed = 0.95
        phase = .lift
    }

    /// 動きを省いて、手紙を読む状態にする
    func finish() {
        holdProgress = 1
        phase = .read
        elapsed = Self.timeline.last!.start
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
        if let next = Self.timeline.last(where: { $0.start <= elapsed + 1e-6 })?.phase, next > phase { phase = next }
    }
}
