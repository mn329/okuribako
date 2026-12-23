import SwiftUI

/// 丸い写真。無ければ、名前の 1 文字目を出す
struct AvatarView: View {
    let name: String
    let icon: Data?
    var size = 44.0

    /// 同じ名前なら、だれの端末でも同じ色になる
    private var color: BoxColor {
        let colors: [BoxColor] = [.red, .green, .blue, .purple, .orange, .pink]
        return colors[name.unicodeScalars.reduce(0) { ($0 + Int($1.value)) % colors.count }]
    }

    var body: some View {
        Group {
            if let icon, let image = UIImage(data: icon) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                LinearGradient(colors: [color.meshColors[0], color.base], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .overlay {
                        if let initial = name.first {
                            Text(String(initial)).font(.system(size: size * 0.42, weight: .bold, design: .rounded)).foregroundStyle(.white)
                        } else {
                            Image(systemName: "person.fill").font(.system(size: size * 0.42)).foregroundStyle(.white)
                        }
                    }
            }
        }
        .frame(width: size, height: size)
        .clipShape(.circle)
        .accessibilityHidden(true)
    }
}

/// 写真・名前・ひとことを 1 行に並べる
struct PersonRow: View {
    let name: String
    let card: ProfileCard?
    /// ひとことの代わりに出すもの
    var detail: String?

    var body: some View {
        HStack(spacing: 12) {
            AvatarView(name: name, icon: card?.icon)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).foregroundStyle(Color.primary)
                if let line = detail ?? card?.bio { Text(line).font(.footnote).foregroundStyle(.secondary).lineLimit(1) }
            }
        }
    }
}
