import SwiftUI

/// 公開しているページ。中身を直しても、アプリの更新は要らない
enum LegalPage: String, CaseIterable {
    case terms, privacy, support

    var title: String {
        switch self {
        case .terms: "利用規約"
        case .privacy: "プライバシーポリシー"
        case .support: "お問い合わせ"
        }
    }

    var url: URL { URL(string: "https://github.com/mn329/okuribako/blob/main/docs/\(rawValue).md")! }
}

/// ログインのボタンのそばに出す。ログインしない人にも当てはまる書き方にする
struct AgreementNote: View {
    private var text: AttributedString {
        let terms = "[\(LegalPage.terms.title)](\(LegalPage.terms.url))", privacy = "[\(LegalPage.privacy.title)](\(LegalPage.privacy.url))"
        return (try? AttributedString(markdown: "利用を始めると、\(terms)と\(privacy)に同意したことになります。")) ?? AttributedString()
    }

    var body: some View {
        Text(text).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
    }
}

struct LegalSection: View {
    var body: some View {
        Section {
            ForEach(LegalPage.allCases, id: \.self) { page in
                Link(destination: page.url) {
                    HStack {
                        Text(page.title).foregroundStyle(Color.primary)
                        Spacer()
                        Image(systemName: "arrow.up.right").font(.footnote).foregroundStyle(.secondary).accessibilityHidden(true)
                    }
                }
            }
        }
    }
}
