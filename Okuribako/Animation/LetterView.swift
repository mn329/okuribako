import SwiftUI

/// 箱から出てくる手紙
struct LetterView: View {
    let box: Box
    let photo: UIImage?
    let memories: [UIImage]
    /// 写真のピントが合い、本文が浮かんでくる
    let revealed: Bool

    @State private var viewing: MemoryIndex?

    private var paper: LetterPaper { box.letter?.paper ?? .cream }

    var body: some View {
        ScrollView {
            LetterPage(box: box, photo: photo, memories: memories, revealed: revealed) { viewing = MemoryIndex(id: $0) }
                .padding(20)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(paper.ink)
        .background(paper.color)
        .clipShape(.rect(cornerRadius: 36))
        .environment(\.colorScheme, paper.isDark ? .dark : .light)
        .fullScreenCover(item: $viewing) { MemoryViewer(images: memories, index: $0.id) }
    }
}

/// 手紙の紙面。画面と、保存する画像の両方で使う
struct LetterPage: View {
    let box: Box
    let photo: UIImage?
    let memories: [UIImage]
    let revealed: Bool
    let onSelectMemory: (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var style: LetterStyle { box.letter ?? LetterStyle() }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            hero
            Text("\((box.openedAt ?? .now).formatted(.monthDay))にひらいた箱")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 20)
                .modifier(Rise(revealed: revealed, order: 0))
            Text(box.title)
                .font(style.font.title)
                .padding(.top, 4)
                .modifier(Rise(revealed: revealed, order: 1))
                .accessibilityAddTraits(.isHeader)
            if !box.message.isEmpty {
                Text(box.message)
                    .font(style.font.body)
                    .lineSpacing(9)
                    .textRenderer(LineReveal(progress: revealed ? 1 : 0))
                    .animation(reduceMotion ? nil : .linear(duration: 2.4).delay(0.5), value: revealed)
                    .padding(.top, 12)
            }
            if !memories.isEmpty { album.modifier(Rise(revealed: revealed, order: 6)) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var album: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("思い出")
                .font(style.font.headline)
                .accessibilityAddTraits(.isHeader)
            // 画像にするときも描かれるように、遅延しない並べ方にする
            Grid(horizontalSpacing: 10, verticalSpacing: 12) {
                ForEach(Array(stride(from: 0, to: memories.count, by: 3)), id: \.self) { row in
                    GridRow {
                        ForEach(row..<row + 3, id: \.self) { index in
                            if index < memories.count { memory(index) } else { Color.clear.frame(height: 1) }
                        }
                    }
                }
            }
        }
        .padding(.top, 32)
    }

    private func memory(_ index: Int) -> some View {
        Button { onSelectMemory(index) } label: {
            MemoryPrint(image: memories[index])
                .shadow(color: .black.opacity(0.18), radius: 5, y: 3)
                .rotationEffect(.degrees(index.isMultiple(of: 2) ? -1.5 : 1.5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("思い出の写真 \(index + 1)")
    }

    private var hero: some View {
        Group {
            if let photo {
                Image(uiImage: photo)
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
