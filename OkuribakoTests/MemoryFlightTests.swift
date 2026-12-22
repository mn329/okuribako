import Testing
@testable import Okuribako

struct MemoryFlightTests {
    @Test func photosAppearOneByOne() {
        #expect(MemoryFlight.at(0, index: 0).opacity == 0)
        #expect(MemoryFlight.at(0.3, index: 0).opacity == 1)
        #expect(MemoryFlight.at(0.3, index: 1).opacity == 0)
        #expect(MemoryFlight.at(0.8, index: 1).opacity == 1)
    }

    /// 手紙に移る直前に、全部の写真が見えていて、中心が画面からはみ出さない
    @Test(arguments: 0..<6) func settlesInsideTheScreen(index: Int) {
        let flight = MemoryFlight.at(4, index: index)
        #expect(flight.opacity == 1)
        #expect(flight.scale > 0.7)
        #expect(abs(flight.x) < 0.33)
        #expect(abs(flight.y) < 0.36)
    }
}
