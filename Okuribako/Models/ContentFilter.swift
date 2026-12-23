import Foundation

/// だれでも見られるプロフィールに、載せない言葉。漏れた分は、通報で対応する
enum ContentFilter {
    /// 「パチンコ」のような普通の言葉まで断らないよう、カタカナをひらがなに直しては比べない
    private static let words = [
        "死ね", "しねよ", "殺す", "ころす", "殺して", "レイプ", "強姦", "児童ポルノ", "援助交際", "援交", "パパ活",
        "セックス", "せっくす", "ちんこ", "ちんぽ", "チンポ", "まんこ", "おまんこ", "オマンコ", "キチガイ", "きちがい",
        "fuck", "nigger", "nigga", "faggot", "bitch", "porn", "whore", "pussy",
    ]

    static func isOffensive(_ text: String) -> Bool {
        // 間に記号や空白を挟んで避けられないようにする
        // 「こころすこやか」を「ころす」と間違えない
        let text = text.lowercased().filter { $0.isLetter || $0.isNumber }.replacingOccurrences(of: "こころす", with: "")
        return words.contains { text.contains($0) }
    }
}
