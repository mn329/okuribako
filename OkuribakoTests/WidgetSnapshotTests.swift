import Foundation
import Testing
@testable import Okuribako

struct WidgetSnapshotTests {
    private let now = date("2026-12-22T10:00:00+09:00")
    private func box(_ title: String, _ day: String, _ origin: BoxOrigin = .received, opened: Bool = false) -> Box {
        var box = makeBox(title: title, message: "ひみつ", openDate: date("\(day)T00:00:00+09:00"), origin: origin)
        if opened { box.openedAt = now }
        return box
    }

    @Test func showsTheSoonestBox() {
        let snapshot = WidgetSnapshot(boxes: [box("正月", "2027-01-01"), box("クリスマス", "2026-12-25", .created)])
        #expect(snapshot.next(at: now)?.title == "クリスマス")
        // 開ける日を過ぎた「つくった箱」は、自分で開けるものではないので次へ進む
        #expect(snapshot.next(at: date("2026-12-26T09:00:00+09:00"))?.title == "正月")
    }

    @Test func aBoxReadyToOpenComesFirstUntilOpened() {
        let ready = box("届いた箱", "2026-12-20"), later = box("あと", "2026-12-24")
        #expect(WidgetSnapshot(boxes: [later, ready]).next(at: now)?.title == "届いた箱")
        #expect(WidgetSnapshot(boxes: [later, box("届いた箱", "2026-12-20", opened: true)]).next(at: now)?.title == "あと")
    }

    @Test func aSentBoxIsShownThroughItsDay() {
        let snapshot = WidgetSnapshot(boxes: [box("今日届く", "2026-12-22", .created)])
        #expect(snapshot.next(at: now)?.title == "今日届く")
    }

    @Test func nothingToShow() {
        #expect(WidgetSnapshot(boxes: []).next(at: now) == nil)
    }

    @Test func neverContainsTheMessage() throws {
        let data = try JSONEncoder().encode(WidgetSnapshot(boxes: [box("箱", "2026-12-25")]))
        let json = try #require(String(data: data, encoding: .utf8))
        #expect(json.contains("箱"))
        #expect(!json.contains("ひみつ"))
    }
}

struct BoxLinkTests {
    @Test func roundTrips() {
        let id = UUID()
        #expect(BoxLink.id(from: BoxLink.url(for: id)) == id)
        #expect(BoxLink.id(from: ShareCode.link(for: "K7QM3XPA")) == nil)
    }
}
