import Foundation
import SwiftUI

enum BoxColor: String, Codable, CaseIterable, Sendable {
    case red, pink, orange, gold, green, aqua, blue, purple, silver, black
}

enum BoxOrigin: String, Codable, Sendable {
    case created, received
}

struct Box: Identifiable, Codable, Hashable, Sendable {
    var id = UUID()
    var title: String
    /// 受け取った箱で中身が未取得なら空
    var message: String
    /// 送り主の端末での「開ける日 0:00」を表す絶対時刻
    var openDate: Date
    var color: BoxColor
    var origin: BoxOrigin
    var photoFileName: String?
    var thumbFileName: String?
    /// 思い出の写真。演出で浮かぶ順。前の版で保存した箱には項目が無い
    var memoryFileNames: [String]?
    var createdAt: Date
    var openedAt: Date?
    var shareCode: String?
    /// 送信を始めたコード。返事が途切れても、同じコードで送り直したり消したりできるように残す
    var pendingShareCode: String?
    var isContentFetched = true
    /// ファイルで受け取った箱の、送り主側での id。重複判定に使う
    var sourceID: UUID?
    /// 手紙の見た目。前の版で保存した箱と、まだ中身が届いていない箱には無い
    var letter: LetterStyle?
    /// フレンドから届いた箱の、送り主の名前
    var senderName: String?
    /// この箱を届けたフレンドの id
    var deliveredTo: [String]?
}

extension Box {
    func canOpen(now: Date) -> Bool {
        now >= openDate
    }

    func remainingDays(now: Date, calendar: Calendar) -> Int {
        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: now),
            to: calendar.startOfDay(for: openDate)
        ).day ?? 0
        return max(0, days)
    }
}

/// 箱の中身。開ける日まで受け取り側に渡さない部分
struct BoxContent: Sendable, Equatable {
    var message: String
    var photoJPEG: Data?
    /// 思い出の写真。演出で浮かぶ順
    var memories: [Data] = []
    var letter: LetterStyle?

    static let maxMemories = 6
}

extension BoxColor {
    /// 最初の版には無かった色
    var isNew: Bool { ![.red, .blue, .green, .gold, .purple].contains(self) }

    var base: Color { Color(hex: palette.base) }

    /// 3×3 の MeshGradient 用
    var meshColors: [Color] {
        let p = palette
        return [p.light, p.light, p.mid, p.base, p.base, p.mid, p.deep, p.deep, p.base].map(Color.init(hex:))
    }

    var name: String {
        switch self {
        case .red: "赤"
        case .pink: "ピンク"
        case .orange: "オレンジ"
        case .gold: "金"
        case .green: "緑"
        case .aqua: "水色"
        case .blue: "青"
        case .purple: "紫"
        case .silver: "シルバー"
        case .black: "黒"
        }
    }

    private var palette: (light: UInt32, mid: UInt32, deep: UInt32, base: UInt32) {
        switch self {
        case .red: (0xFF9A8B, 0xFF4D6D, 0xB5172F, 0xE0344C)
        case .pink: (0xFFC4DD, 0xFF78AE, 0xB92C6E, 0xEB5A95)
        case .orange: (0xFFD2A6, 0xFF9147, 0xB54A10, 0xEE7324)
        case .aqua: (0xB8F2F5, 0x3CC8DA, 0x0D6A80, 0x1E9DB4)
        case .silver: (0xC3CCD9, 0xA0ABBC, 0x4C586A, 0x7F8B9E)
        case .black: (0x74748A, 0x3A3A48, 0x121218, 0x2A2A34)
        case .blue: (0x9FD3FF, 0x4F7DFF, 0x1D3FB0, 0x3567E8)
        case .green: (0xA8F0C6, 0x2FCF85, 0x0F7A4C, 0x1FAE6B)
        case .gold: (0xFFF1B0, 0xF5BD3A, 0xB07A12, 0xE2A92A)
        case .purple: (0xE0C3FF, 0x9B5CFF, 0x4B1FA0, 0x7A3FF0)
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double(hex >> 16 & 0xFF) / 255,
            green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}
