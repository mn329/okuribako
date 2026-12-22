import Foundation
import Testing
@testable import Okuribako

struct BoxTests {
    let openDate = date("2026-12-25T00:00:00+09:00")

    @Test func opensExactlyAtTheOpenDate() {
        let box = makeBox(openDate: openDate)
        #expect(box.canOpen(now: openDate))
        #expect(!box.canOpen(now: openDate.addingTimeInterval(-1)))
    }

    @Test(arguments: [
        ("2026-12-22T00:00:00+09:00", 3),
        ("2026-12-22T23:59:00+09:00", 3),
        ("2026-12-24T23:59:00+09:00", 1),
        ("2026-12-25T00:00:00+09:00", 0),
        ("2026-12-26T12:00:00+09:00", 0),
    ])
    func countsCalendarDaysUntilOpenDate(now: String, days: Int) {
        #expect(makeBox(openDate: openDate).remainingDays(now: date(now), calendar: tokyo) == days)
    }
}
