import RealityKit
import Testing
@testable import Okuribako

@MainActor
struct GiftBoxRigTests {
    /// 待っているあいだと長押し中に、箱がどれだけ動いたか
    private func movement(reduceMotion: Bool) -> (idle: Float, charging: Float) {
        let rig = GiftBoxRig()
        rig.reduceMotion = reduceMotion
        rig.build(color: .red)
        let turntable = rig.root.children[0]
        rig.advance(by: 1.0 / 60)
        let start = turntable.orientation
        var idle: Float = 0, charging: Float = 0
        for _ in 0..<120 {
            rig.advance(by: 1.0 / 60)
            idle = max(idle, (turntable.orientation * start.inverse).angle)
        }
        rig.phase = .charging
        rig.holdProgress = 1
        for _ in 0..<30 {
            rig.advance(by: 1.0 / 60)
            charging = max(charging, abs(turntable.position.x))
        }
        return (idle, charging)
    }

    @Test func swaysAndTrembles() {
        let movement = movement(reduceMotion: false)
        #expect(movement.idle > 0.01)
        #expect(movement.charging > 0)
    }

    @Test func staysStillWhenMotionIsReduced() {
        let movement = movement(reduceMotion: true)
        #expect(movement.idle < 0.001)
        #expect(movement.charging == 0)
    }
}
