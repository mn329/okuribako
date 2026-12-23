import SwiftUI

/// 箱を 1 つずつ大きく見せる一覧。「とどいた」「つくった」の両方で使う
struct BoxCarouselView: View {
    let origin: BoxOrigin
    /// いま作った、または届いた箱
    let newBoxID: Box.ID?
    var onCreate: () -> Void
    var onReceive: () -> Void

    @Environment(BoxStore.self) private var store
    @State private var currentID: Box.ID?
    @State private var openingBox: Box?
    @State private var sendingBox: Box?
    @State private var deletingBox: Box?
    @State private var reportingBox: Box?
    @State private var runner = ActionRunner()
    @State private var errorMessage: String?

    private var boxes: [Box] { store.boxes.filter { $0.origin == origin } }
    private var current: Box? { boxes.first { $0.id == currentID } ?? boxes.first }
    private var label: String { origin == .received ? "とどいた箱" : "つくった箱" }

    var body: some View {
        NavigationStack {
            Group {
                if boxes.isEmpty { emptyView } else { content }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.paper)
            .toolbar { toolbar }
        }
        // 作った箱・届いた箱を、すぐ目の前に出す。このタブを初めて開くときにも効かせる
        .onChange(of: newBoxID, initial: true) { _, id in
            if let id, boxes.contains(where: { $0.id == id }) { withAnimation { currentID = id } }
        }
        // 消したあとは隣の箱を選び直す。見えている箱と、「送る」「削除」の相手をずらさない
        .onChange(of: boxes.map(\.id)) { old, new in
            guard let removed = old.firstIndex(where: { !new.contains($0) }), !new.isEmpty else { return }
            if let currentID, new.contains(currentID) { return }
            currentID = new[min(removed, new.count - 1)]
        }
        .fullScreenCover(item: $openingBox) { OpenBoxView(box: $0) }
        .sheet(item: $sendingBox) { SendBoxView(box: $0) }
        .alert(
            "「\(deletingBox?.title ?? "")」を削除しますか？",
            isPresented: Binding(presenting: $deletingBox),
            presenting: deletingBox
        ) { box in
            Button("キャンセル", role: .cancel) {}
            Button("削除", role: .destructive) { delete(box) }
        } message: { box in
            Text(box.origin == .created && (box.shareCode ?? box.pendingShareCode) != nil
                ? "相手がまだ開けていなければ、受け取り済みでも開けられなくなります。"
                : "元に戻せません。")
        }
        .reportDialog(isPresented: Binding(presenting: $reportingBox), message: "運営が内容を確認します。この箱は一覧から消えます。送り主には通知されません。") { [reportingBox] reason in
            guard let reportingBox else { return }
            runner.run { try await store.report(reportingBox, reason: reason) }
        }
        .errorAlert(runner)
        .alert("箱の削除", isPresented: Binding(presenting: $errorMessage)) {} message: {
            Text(errorMessage ?? "")
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if origin == .received {
            ToolbarItem(placement: .topBarLeading) {
                Button("受け取る", systemImage: "square.and.arrow.down", action: onReceive)
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button("箱を作る", systemImage: "plus", action: onCreate)
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            header
            // 日付が変わった瞬間に「きょう」へ切り替わるよう、1 分ごとに見直す
            TimelineView(.everyMinute) { context in
                carousel(now: max(context.date, .now))
            }
            dots.padding(.top, 18)
            actions.padding(.vertical, 18)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("おくりばこ")
                .font(.system(.largeTitle, design: .serif, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            Text("\(label) \(boxes.count)つ" + (boxes.count > 1 ? "・左右にスワイプ" : ""))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 22)
        .padding(.bottom, 16)
    }

    private func carousel(now: Date) -> some View {
        GeometryReader { proxy in
            let cardWidth = min(proxy.size.width * 0.74, 340)
            ScrollView(.horizontal) {
                LazyHStack(spacing: 14) {
                    ForEach(boxes) { box in
                        BoxCarouselItem(box: box, label: box.senderName.map { "\($0)さんから" } ?? label, now: now, isCurrent: box.id == current?.id) {
                            openingBox = box
                        } onDelete: {
                            deletingBox = box
                        } onReport: {
                            reportingBox = box
                        }
                        .frame(width: cardWidth)
                        .scrollTransition { view, phase in
                            view
                                .scaleEffect(phase.isIdentity ? 1 : 0.9)
                                .opacity(phase.isIdentity ? 1 : 0.6)
                        }
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, (proxy.size.width - cardWidth) / 2, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $currentID)
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
        .frame(maxHeight: 520)
    }

    private var dots: some View {
        HStack(spacing: 7) {
            ForEach(boxes) { box in
                Circle()
                    .fill(.primary.opacity(box.id == current?.id ? 1 : 0.3))
                    .frame(width: 7, height: 7)
            }
        }
        .animation(.default, value: currentID)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var actions: some View {
        if origin == .created {
            Button("この箱を送る", systemImage: "paperplane.fill") { sendingBox = current }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .accessibilityLabel("送る")
        }
    }

    private var emptyView: some View {
        ContentUnavailableView {
            Label("まだ箱がありません", systemImage: "gift")
        } description: {
            Text("大切な日に開くメッセージ箱を作って、届けましょう。")
        } actions: {
            Button("箱を作る", action: onCreate).buttonStyle(.glassProminent)
            Button("受け取る", action: onReceive).buttonStyle(.glass)
        }
    }

    private func delete(_ box: Box) {
        Task {
            do {
                try await store.delete(box)
            } catch {
                errorMessage = userMessage(for: error)
            }
        }
    }
}

private struct BoxCarouselItem: View {
    let box: Box
    let label: String
    let now: Date
    let isCurrent: Bool
    let onOpen: () -> Void
    let onDelete: () -> Void
    let onReport: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShowingDate = false
    @State private var refusals = 0

    private var status: BoxCardView.Status {
        if !box.canOpen(now: now) {
            return isShowingDate ? .openDate(box.openDate) : .waiting(days: box.remainingDays(now: now, calendar: .current))
        }
        return box.openedAt == nil ? .ready : .opened
    }

    var body: some View {
        BoxCardView(title: box.title, color: box.color, status: status, label: label, isAnimated: isCurrent)
            .keyframeAnimator(initialValue: 0.0, trigger: reduceMotion ? 0 : refusals) { view, angle in
                view.rotationEffect(.degrees(angle))
            } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(-3, duration: 0.08)
                    CubicKeyframe(3, duration: 0.12)
                    CubicKeyframe(-2, duration: 0.12)
                    CubicKeyframe(0, duration: 0.12)
                }
            }
            .contentShape(.rect(cornerRadius: 34))
            .onTapGesture { box.canOpen(now: .now) ? onOpen() : refuse() }
            .onLongPressGesture { if !box.canOpen(now: .now) { refuse() } }
            .sensoryFeedback(.warning, trigger: refusals)
            .task(id: refusals) {
                guard refusals > 0 else { return }
                withAnimation { isShowingDate = true }
                try? await Task.sleep(for: .seconds(3))
                guard !Task.isCancelled else { return }
                withAnimation { isShowingDate = false }
            }
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("box-\(box.title)")
            .overlay(alignment: .topTrailing) {
                // 隣の箱を間違えて消さないように、中央の箱にだけ出す
                if isCurrent {
                    Menu {
                        // ファイルで受け取った箱は、サーバーに無い
                        if box.origin == .received && box.shareCode != nil {
                            Button("この箱を通報", systemImage: "exclamationmark.bubble", action: onReport)
                        }
                        Button("箱を削除", systemImage: "trash", role: .destructive, action: onDelete)
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(.black.opacity(0.28), in: .circle)
                            .frame(width: 48, height: 48)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .padding(8)
                    .accessibilityLabel("「\(box.title)」のメニュー")
                }
            }
            .shadow(color: Color(hex: 0x8A4B3A).opacity(0.22), radius: 18, y: 10)
    }

    private func refuse() {
        refusals += 1
    }
}

extension Color {
    static let night = Color(hex: 0x0D0D10)
    /// 一覧や設定の地の色
    static let paper = Color(hex: 0xFFF6EC)
    static let brand = Color(hex: 0xD42E4A)
}

extension View {
    /// 標準の灰色の地を、温かい色に替える
    func warmForm() -> some View {
        scrollContentBackground(.hidden).background(Color.paper)
    }
}

extension Binding where Value == Bool {
    /// 値があるあいだ true になる
    init<T: Sendable>(presenting item: Binding<T?>) {
        self.init(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
    }
}
