/// 通報する相手。人なら利用者 ID、箱ならコード
enum ReportTarget: Equatable, Sendable {
    case person(id: String), box(code: String)
}

enum ReportReason: String, CaseIterable, Sendable {
    case harassment, inappropriate, impersonation, other

    var label: String {
        switch self {
        case .harassment: "嫌がらせ・迷惑行為"
        case .inappropriate: "不適切な写真や文章"
        case .impersonation: "なりすまし"
        case .other: "その他"
        }
    }
}
