import SwiftUI

/// 箱を開けたあとの手紙の見た目
struct LetterStyle: Hashable, Sendable {
    var paper = LetterPaper.cream
    var font = LetterFont.serif
    var effect = OpeningEffect.none
}

/// 保存・送信では文字列の組にする。知らない選択肢は標準に戻し、箱は開けられるようにする
extension LetterStyle: Codable {
    var fields: [String: String] {
        ["paper": paper.rawValue, "font": font.rawValue, "effect": effect.rawValue]
    }

    init(fields: [String: String]) {
        self.init(
            paper: fields["paper"].flatMap(LetterPaper.init) ?? .cream,
            font: fields["font"].flatMap(LetterFont.init) ?? .serif,
            effect: fields["effect"].flatMap(OpeningEffect.init) ?? OpeningEffect.none
        )
    }

    init(from decoder: any Decoder) throws {
        self.init(fields: try decoder.singleValueContainer().decode([String: String].self))
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(fields)
    }
}

/// 便箋
enum LetterPaper: String, CaseIterable, Sendable {
    case cream, cherry, sky, leaf, night

    var name: String {
        switch self {
        case .cream: "生成り"
        case .cherry: "桜色"
        case .sky: "空色"
        case .leaf: "若草色"
        case .night: "夜空"
        }
    }

    var isDark: Bool { self == .night }

    var color: Color {
        switch self {
        case .cream: Color(hex: 0xFFFDF8)
        case .cherry: Color(hex: 0xFFF1F4)
        case .sky: Color(hex: 0xEFF7FF)
        case .leaf: Color(hex: 0xF3FAEE)
        case .night: Color(hex: 0x1B2747)
        }
    }

    /// 便箋の後ろに広がる色
    var desk: Color {
        switch self {
        case .cream: Color(hex: 0xF4EFE6)
        case .cherry: Color(hex: 0xF6D9E1)
        case .sky: Color(hex: 0xCFE2F5)
        case .leaf: Color(hex: 0xD8E8CC)
        case .night: Color(hex: 0x0B1226)
        }
    }

    var ink: Color { isDark ? Color(hex: 0xF6F2E6) : Color(hex: 0x1C1C1E) }
}

/// 書体
enum LetterFont: String, CaseIterable, Sendable {
    case serif, sans, round

    var name: String {
        switch self {
        case .serif: "明朝"
        case .sans: "ゴシック"
        case .round: "丸ゴシック"
        }
    }

    var title: Font { font(.title, size: 28, weight: .bold) }
    var headline: Font { font(.headline, size: 17, weight: .semibold) }
    var body: Font { font(.body, size: 17, weight: .regular) }

    private func font(_ style: Font.TextStyle, size: CGFloat, weight: Font.Weight) -> Font {
        switch self {
        case .serif: .system(style, design: .serif, weight: weight)
        case .sans: .system(style, weight: weight)
        // システムの丸い書体は日本語に効かないので、iOS に入っている丸ゴシックを使う
        case .round: .custom("HiraMaruProN-W4", size: size, relativeTo: style)
        }
    }
}

/// 箱が開いたあとに舞うもの
enum OpeningEffect: String, CaseIterable, Sendable {
    case none, snow, petals, confetti, hearts, sparkles

    var name: String {
        switch self {
        case .none: "なし"
        case .snow: "雪"
        case .petals: "花びら"
        case .confetti: "紙吹雪"
        case .hearts: "ハート"
        case .sparkles: "きらめき"
        }
    }

    var symbol: String {
        switch self {
        case .none: "circle.slash"
        case .snow: "snowflake"
        case .petals: "camera.macro"
        case .confetti: "party.popper"
        case .hearts: "heart.fill"
        case .sparkles: "sparkles"
        }
    }
}
