import simd
import Testing
@testable import Okuribako

@MainActor
struct RibbonPathTests {
    private func strands(at time: Float) -> [RibbonPath.Strand] {
        let untied = RibbonPath.untied(at: time, hold: 1), slipped = RibbonPath.slipped(at: time)
        return [
            RibbonPath.arm(side: 1, untied: untied, slipped: slipped), RibbonPath.arm(side: -1, untied: untied, slipped: slipped),
            RibbonPath.band(slipped: slipped),
        ]
    }

    private func length(_ strand: RibbonPath.Strand) -> Float {
        zip(strand.positions, strand.positions.dropFirst()).map { distance($0, $1) }.reduce(0, +)
    }

    /// 途中で切れたり、縮んで消えたりしない
    @Test func staysInOnePiece() {
        let before = strands(at: 0).map(length)
        for step in 0...108 {
            for (strand, full) in zip(strands(at: Float(step) / 60), before) {
                for (a, b) in zip(strand.positions, strand.positions.dropFirst()) { #expect(distance(a, b) < 0.12) }
                #expect(length(strand) > full * 0.6, "\(step)")
            }
        }
    }

    @Test func neverCutsThroughTheBox() {
        for step in 0...108 {
            for point in strands(at: Float(step) / 60).flatMap(\.positions) {
                let isInsideLid = abs(point.x) < 0.9 && abs(point.z) < 0.9 && point.y < 0.78 && point.y > 0.5
                let isInsideBody = abs(point.x) < 0.84 && abs(point.z) < 0.84 && point.y < 0.5
                #expect(!isInsideLid && !isInsideBody, "\(step) \(point)")
            }
        }
    }

    /// ふたが上がる前に、すべて床に落ちている
    @Test func isOnTheFloorBeforeTheLidRises() {
        for point in strands(at: RibbonPath.end).flatMap(\.positions) { #expect(point.y < -0.4) }
        #expect(Double(RibbonPath.end) <= OpeningSequence.liftStart)
    }

    @Test func movesSmoothly() {
        for step in 0..<216 {
            for (a, b) in zip(strands(at: Float(step) / 120), strands(at: Float(step + 1) / 120)) {
                for (p, q) in zip(a.positions, b.positions) { #expect(distance(p, q) < 0.16, "\(step)") }
            }
        }
    }

    /// 斜めに出た端がふたの角を越えると、帯の幅が角にめり込んで切れ目が見える
    @Test func looseEndsStayOnTheLid() {
        for step in 0...10 {
            let arm = RibbonPath.arm(side: 1, untied: Float(step) / 10, slipped: 0)
            for (point, across) in zip(arm.positions, arm.across) where abs(point.z) > 0.01 {
                for edge in [point + across * 0.12, point - across * 0.12] {
                    #expect(max(abs(edge.x), abs(edge.z)) < RibbonPath.lidHalf + 0.014, "\(step)")
                }
            }
        }
    }

    /// 滑り落ちるところが目で追えるだけの時間、ふたの上に残っている
    @Test func leavesTheLidSlowlyEnoughToFollow() {
        let frames = (0...240).filter { step in
            let tail = RibbonPath.band(slipped: RibbonPath.slipped(at: Float(step) / 120)).positions[0]
            return tail.y > RibbonPath.lidTop
        }
        #expect(frames.count >= 32)
    }

    @Test func loopsAreDrawnIntoTheKnot() {
        let open = RibbonPath.loop(side: 1, untied: 0), pulled = RibbonPath.loop(side: 1, untied: 1)
        #expect(open.positions.map(\.x).max()! > 0.6)
        #expect(pulled.positions.map { abs($0.x) }.max()! < 0.01)
    }
}
