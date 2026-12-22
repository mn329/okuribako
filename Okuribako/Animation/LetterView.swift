import SwiftUI

/// 箱から出てくる手紙
struct LetterView: View {
    let box: Box
    let photoURL: URL?
    let memories: [UIImage]
    /// 写真のピントが合い、本文が浮かんでくる
    let revealed: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var viewing: MemoryIndex?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero
                Text("\((box.openedAt ?? .now).formatted(.monthDay))にひらいた箱")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top, 20)
                    .modifier(Rise(revealed: revealed, order: 0))
                Text(box.title)
                    .font(.system(.title, design: .serif, weight: .bold))
                    .padding(.top, 4)
                    .modifier(Rise(revealed: revealed, order: 1))
                    .accessibilityAddTraits(.isHeader)
                Text(box.message)
                    .font(.system(.body, design: .serif))
                    .lineSpacing(9)
                    .foregroundStyle(Color(hex: 0x2C2C2E))
                    .textRenderer(LineReveal(progress: revealed ? 1 : 0))
                    .animation(reduceMotion ? nil : .linear(duration: 2.4).delay(0.5), value: revealed)
                    .padding(.top, 12)
                if !memories.isEmpty { album.modifier(Rise(revealed: revealed, order: 6)) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(Color(hex: 0x1C1C1E))
        .background(Color(hex: 0xFFFDF8))
        .clipShape(.rect(cornerRadius: 36))
        .environment(\.colorScheme, .light)
        .fullScreenCover(item: $viewing) { MemoryViewer(images: memories, index: $0.id) }
    }

    private var album: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("思い出")
                .font(.system(.headline, design: .serif))
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 12) {
                ForEach(memories.indices, id: \.self) { index in
                    Button { viewing = MemoryIndex(id: index) } label: {
                        MemoryPrint(image: memories[index])
                            .shadow(color: .black.opacity(0.18), radius: 5, y: 3)
                            .rotationEffect(.degrees(index.isMultiple(of: 2) ? -1.5 : 1.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("思い出の写真 \(index + 1)")
                }
            }
        }
        .padding(.top, 32)
    }

    private var hero: some View {
        Group {
            if let photoURL, let image = UIImage(contentsOfFile: photoURL.path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .accessibilityLabel("箱に入っていた写真")
            } else {
                LinearGradient(colors: [box.color.meshColors[0], box.color.base, box.color.meshColors[6]], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .frame(height: 220)
                    .overlay {
                        Image(systemName: "gift.fill").font(.system(size: 74)).foregroundStyle(.white)
                    }
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity)
        .blur(radius: revealed || reduceMotion ? 0 : 12)
        .clipShape(.rect(cornerRadius: 24))
        .animation(.easeOut(duration: 1), value: revealed)
    }
}

private struct Rise: ViewModifier {
    let revealed: Bool
    let order: Int

    func body(content: Content) -> some View {
        content
            .opacity(revealed ? 1 : 0)
            .offset(y: revealed ? 0 : 8)
            .animation(.easeOut(duration: 0.7).delay(Double(order) * 0.22), value: revealed)
    }
}

/// 本文を 1 行ずつ浮かび上がらせる
private struct LineReveal: TextRenderer {
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        let overlap = 2.0
        let position = progress * (Double(layout.count) + overlap)
        for (index, line) in layout.enumerated() {
            let amount = min(1, max(0, (position - Double(index)) / overlap))
            var copy = context
            copy.opacity = amount
            copy.translateBy(x: 0, y: (1 - amount) * 8)
            if amount < 1 { copy.addFilter(.blur(radius: (1 - amount) * 4)) }
            copy.draw(line)
        }
    }
}

/// 手紙が箱から手前へ飛び出す軌道。位置・大きさ・傾きを別々のカーブで動かし、途中で止めない
struct LetterFlight {
    var y = -40.0
    var scale = 0.2
    var tilt = 70.0
    var opacity = 0.0

    static let start: TimeInterval = 1.86
    static let duration: TimeInterval = 1.8

    @MainActor private static let timeline = KeyframeTimeline(initialValue: LetterFlight()) {
        KeyframeTrack(\.y) {
            LinearKeyframe(-175, duration: 0.684, timingCurve: .bezier(startControlPoint: .init(x: 0.25, y: 0.6), endControlPoint: .init(x: 0.45, y: 1)))
            LinearKeyframe(0, duration: 1.116, timingCurve: .bezier(startControlPoint: .init(x: 0.45, y: 0), endControlPoint: .init(x: 0.25, y: 1)))
        }
        KeyframeTrack(\.scale) {
            LinearKeyframe(1, duration: 1.8, timingCurve: .bezier(startControlPoint: .init(x: 0.55, y: 0), endControlPoint: .init(x: 0.15, y: 1)))
        }
        KeyframeTrack(\.tilt) {
            LinearKeyframe(-5, duration: 0.684, timingCurve: .bezier(startControlPoint: .init(x: 0.3, y: 0.7), endControlPoint: .init(x: 0.4, y: 1)))
            LinearKeyframe(0, duration: 1.116, timingCurve: .bezier(startControlPoint: .init(x: 0.4, y: 0), endControlPoint: .init(x: 0.2, y: 1)))
        }
        KeyframeTrack(\.opacity) {
            LinearKeyframe(1, duration: 0.27, timingCurve: .easeOut)
        }
    }

    @MainActor static func at(_ elapsed: TimeInterval) -> LetterFlight {
        timeline.value(time: min(duration, max(0, elapsed - start)))
    }
}
