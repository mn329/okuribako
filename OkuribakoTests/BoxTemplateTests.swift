import Foundation
import Testing
@testable import Okuribako

struct BoxTemplateTests {
    private let now = date("2026-12-22T10:00:00+09:00")
    private func template(_ name: String) throws -> BoxTemplate {
        try #require(BoxTemplate.all.first { $0.name == name })
    }

    @Test(arguments: [
        ("クリスマス", "2026-12-25"), ("お正月", "2027-01-01"), ("バレンタイン", "2027-02-14"),
        ("母の日", "2027-05-09"), ("父の日", "2027-06-20"),
    ])
    func picksTheNextOccurrence(name: String, day: String) throws {
        #expect(try template(name).openDate(from: now, calendar: tokyo) == date("\(day)T00:00:00+09:00"))
    }

    @Test func usesTodayOnTheDayAndNextYearAfterIt() throws {
        let christmas = try template("クリスマス")
        #expect(christmas.openDate(from: date("2026-12-25T21:00:00+09:00"), calendar: tokyo) == date("2026-12-25T00:00:00+09:00"))
        #expect(christmas.openDate(from: date("2026-12-26T00:00:00+09:00"), calendar: tokyo) == date("2027-12-25T00:00:00+09:00"))
        #expect(try template("母の日").openDate(from: date("2027-05-10T09:00:00+09:00"), calendar: tokyo) == date("2028-05-14T00:00:00+09:00"))
    }

    @Test func fillsAnEmptyDraft() throws {
        let christmas = try template("クリスマス")
        let draft = christmas.apply(to: BoxDraft(openDate: now), replacing: nil, now: now, calendar: tokyo)
        #expect(draft.title == christmas.title)
        #expect(draft.message == christmas.message)
        #expect(draft.color == christmas.color)
        #expect(draft.openDate == date("2026-12-25T00:00:00+09:00"))
    }

    @Test func neverOverwritesWhatWasWritten() throws {
        var draft = BoxDraft(openDate: now)
        draft.message = "自分で書いた文"
        draft = try template("クリスマス").apply(to: draft, replacing: nil, now: now, calendar: tokyo)
        #expect(draft.title == (try template("クリスマス").title))
        #expect(draft.message == "自分で書いた文")
    }

    @Test func switchingReplacesOnlyTheUntouchedParts() throws {
        let christmas = try template("クリスマス"), birthday = try template("誕生日")
        var draft = christmas.apply(to: BoxDraft(openDate: now), replacing: nil, now: now, calendar: tokyo)
        draft.title = "自分のタイトル"
        let switched = birthday.apply(to: draft, replacing: christmas, now: now, calendar: tokyo)
        #expect(switched.title == "自分のタイトル")
        #expect(switched.message == birthday.message)
        // 日が人によって違うものは、開ける日を変えない
        #expect(switched.openDate == draft.openDate)
    }

    @Test func allTemplatesFitTheLimits() {
        #expect(BoxTemplate.all.count == 8)
        #expect(Set(BoxTemplate.all.map(\.id)).count == 8)
        #expect(BoxTemplate.all.allSatisfy { !$0.title.isEmpty && $0.title.count <= 40 && !$0.message.isEmpty })
    }
}
