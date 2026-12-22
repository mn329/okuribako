import Foundation

/// 作成画面で入力する内容
struct BoxDraft: Equatable {
    var title = ""
    var message = ""
    var color = BoxColor.red
    var openDate: Date
    var letter = LetterStyle()
}

/// 贈る場面ごとのひな形。文は下書きで、自由に書き換えられる
struct BoxTemplate: Identifiable, Equatable {
    /// 開ける日の決め方
    enum Day: Equatable {
        /// 人によって違う
        case chosen
        case fixed(month: Int, day: Int)
        /// 5 月の第 2 日曜日、など
        case sunday(month: Int, week: Int)
    }

    let name: String
    let symbol: String
    let title: String
    let message: String
    let color: BoxColor
    let letter: LetterStyle
    let day: Day

    var id: String { name }

    static let all = [
        BoxTemplate(
            name: "クリスマス", symbol: "snowflake", title: "メリークリスマス",
            message: "メリークリスマス。\n今年も一緒に過ごしてくれてありがとう。\nすてきな一日になりますように。",
            color: .green, letter: LetterStyle(paper: .night, effect: .snow), day: .fixed(month: 12, day: 25)
        ),
        BoxTemplate(
            name: "誕生日", symbol: "birthday.cake", title: "お誕生日おめでとう",
            message: "お誕生日おめでとう。\n笑顔いっぱいの一年になりますように。\nこれからもよろしくね。",
            color: .gold, letter: LetterStyle(font: .round, effect: .confetti), day: .chosen
        ),
        BoxTemplate(
            name: "記念日", symbol: "heart", title: "ふたりの記念日",
            message: "今日で、またひとつ記念日を迎えられたね。\nいつもそばにいてくれてありがとう。\nこれからもよろしく。",
            color: .red, letter: LetterStyle(paper: .cherry, effect: .hearts), day: .chosen
        ),
        BoxTemplate(
            name: "お正月", symbol: "sunrise", title: "あけましておめでとう",
            message: "あけましておめでとう。\n昨年はありがとう。\n今年もよろしくお願いします。",
            color: .red, letter: LetterStyle(effect: .sparkles), day: .fixed(month: 1, day: 1)
        ),
        BoxTemplate(
            name: "バレンタイン", symbol: "heart.circle", title: "ハッピーバレンタイン",
            message: "いつもありがとう。\n今日は、日ごろの気持ちを届けます。",
            color: .purple, letter: LetterStyle(paper: .cherry, font: .round, effect: .hearts), day: .fixed(month: 2, day: 14)
        ),
        BoxTemplate(
            name: "母の日", symbol: "camera.macro", title: "お母さん、ありがとう",
            message: "いつもありがとう。\nなかなか言えないけれど、感謝しています。\n体に気をつけて、元気でいてね。",
            color: .red, letter: LetterStyle(paper: .cherry, effect: .petals), day: .sunday(month: 5, week: 2)
        ),
        BoxTemplate(
            name: "父の日", symbol: "mug", title: "お父さん、ありがとう",
            message: "いつもありがとう。\nなかなか言えないけれど、感謝しています。\nたまにはゆっくり休んでね。",
            color: .blue, letter: LetterStyle(paper: .sky, effect: .sparkles), day: .sunday(month: 6, week: 3)
        ),
        BoxTemplate(
            name: "ありがとう", symbol: "hands.clap", title: "ありがとう",
            message: "いつも助けてくれてありがとう。\n言葉にして伝えたくて、この箱を贈ります。",
            color: .blue, letter: LetterStyle(paper: .leaf, font: .round, effect: .petals), day: .chosen
        ),
    ]

    /// 今日を含めて、次に来る日の 0:00。人によって違う日なら nil
    func openDate(from now: Date, calendar: Calendar) -> Date? {
        let today = calendar.startOfDay(for: now)
        let year = calendar.component(.year, from: now)
        return [year, year + 1].lazy.compactMap { date(in: $0, calendar: calendar) }.first { $0 >= today }
    }

    private func date(in year: Int, calendar: Calendar) -> Date? {
        switch day {
        case .chosen: nil
        case .fixed(let month, let day): calendar.date(from: DateComponents(year: year, month: month, day: day))
        case .sunday(let month, let week):
            calendar.date(from: DateComponents(year: year, month: month, weekday: 1, weekdayOrdinal: week))
        }
    }

    /// 空欄と、前に選んだひな形のままの部分だけを入れ替える。自分で書いた部分は残す
    func apply(to draft: BoxDraft, replacing previous: BoxTemplate?, now: Date, calendar: Calendar) -> BoxDraft {
        var draft = draft
        if draft.title.isEmpty || draft.title == previous?.title { draft.title = title }
        if draft.message.isEmpty || draft.message == previous?.message { draft.message = message }
        draft.color = color
        draft.letter = letter
        if let date = openDate(from: now, calendar: calendar) { draft.openDate = date }
        return draft
    }
}
