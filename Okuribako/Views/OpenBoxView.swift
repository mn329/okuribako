import OSLog
import SwiftUI

/// 開封画面。中身を用意 → 長押し → 演出 → 手紙
struct OpenBoxView: View {
    private enum Preparation: Equatable {
        case loading, ready, failed(String)
    }

    let box: Box

    @Environment(BoxStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var sequence = OpeningSequence()
    @State private var preparation = Preparation.loading
    @State private var prepared: Box?
    @State private var photo: UIImage?
    @State private var memories: [UIImage] = []
    @State private var isSending = false
    @State private var isSaving = false
    /// 保存した直後の数秒だけ true
    @State private var isSaved = false
    @State private var isReporting = false
    @State private var runner = ActionRunner()

    private var content: Box { prepared ?? box }
    private var style: LetterStyle { content.letter ?? LetterStyle() }
    /// 夜空の便箋に替わるまでは明るい
    private var isBright: Bool { !(isLetterArriving && style.paper.isDark) }
    /// 箱が奥へ沈み、背景が便箋に合わせた色に変わる
    private var isLetterArriving: Bool { sequence.letterElapsed >= 2.56 }

    var body: some View {
        ZStack {
            background
            boxStage
                .opacity(isLetterArriving ? 0 : 1)
                .scaleEffect(isLetterArriving ? 0.85 : 1)
                .offset(y: isLetterArriving ? 60 : 0)
                .animation(.easeInOut(duration: 0.7), value: isLetterArriving)
            memoryCloud
            letter
            if sequence.phase >= .hinge { EffectView(effect: style.effect, isOnLight: isBright).ignoresSafeArea() }
            controls
        }
        .preferredColorScheme(isBright ? .light : .dark)
        .task { await prepare() }
        .onChange(of: sequence.phase) { _, phase in
            if phase == .read { markOpened() }
        }
        .sheet(isPresented: $isSending) { SendBoxView(box: content) }
        .sheet(isPresented: $isSaving) {
            SaveCardView(box: content, photo: photo, memories: memories) { withAnimation { isSaved = true } }
        }
        .reportDialog(isPresented: $isReporting, message: "運営が内容を確認します。この箱は一覧から消えます。送り主には通知されません。") { reason in
            runner.run {
                try await store.report(content, reason: reason)
                dismiss()
            }
        }
        .errorAlert(runner)
        .task(id: isSaved) {
            guard isSaved, (try? await Task.sleep(for: .seconds(3))) != nil else { return }
            withAnimation { isSaved = false }
        }
    }

    // MARK: - 背景と箱

    private var background: some View {
        ZStack {
            RadialGradient(colors: [Color(hex: 0xFFF6EC), Color(hex: 0xF9D5C5)], center: .init(x: 0.5, y: 0.42), startRadius: 0, endRadius: 420)
            style.paper.desk
                .opacity(isLetterArriving ? 1 : 0)
                .animation(.easeInOut(duration: 0.8), value: isLetterArriving)
        }
        .ignoresSafeArea()
    }

    private var boxStage: some View {
        VStack(spacing: 0) {
            VStack(spacing: 4) {
                Text(box.senderName.map { "\($0)さんから" } ?? (box.origin == .received ? "とどいた箱" : "つくった箱"))
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                Text(box.title)
                    .font(.system(.title, design: .serif, weight: .bold))
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 70)
            .padding(.top, 12)
            .opacity(sequence.phase >= .memories ? 0 : 1)
            .animation(.easeOut(duration: 0.4), value: sequence.phase)
            Spacer(minLength: 0)
            GiftStage(color: box.color, sequence: sequence, isReady: preparation == .ready)
            Spacer(minLength: 0)
            hint.padding(.bottom, 40)
        }
    }

    @ViewBuilder
    private var hint: some View {
        Group {
            switch preparation {
            case .loading:
                ProgressView("箱を用意しています").controlSize(.regular)
            case .failed(let message):
                VStack(spacing: 14) {
                    Text(message).font(.subheadline).multilineTextAlignment(.center)
                    Button("もう一度") { Task { await prepare() } }.buttonStyle(.glass)
                }
                .padding(.horizontal, 32)
            case .ready:
                Text(sequence.phase == .idle ? "長押しで開ける" : "そのまま…")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .glassEffect()
            }
        }
        .frame(minHeight: 44)
        .opacity(sequence.phase >= .untie ? 0 : 1)
        .animation(.easeOut(duration: 0.3), value: sequence.phase >= .untie)
    }

    // MARK: - 思い出の写真

    @ViewBuilder
    private var memoryCloud: some View {
        if sequence.phase == .memories || (sequence.phase == .rise && !memories.isEmpty) {
            ZStack(alignment: .bottom) {
                // 手紙が大きくなる前に消えきる
                MemoryCloud(images: memories, elapsed: sequence.memoryElapsed, recede: min(1, max(0, (sequence.letterElapsed - 1.86) / 0.9)))
                Text("タップで手紙へ")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 24)
                    .opacity(sequence.phase == .memories ? 1 : 0)
                    .animation(.easeOut(duration: 0.3), value: sequence.phase)
            }
            .contentShape(.rect)
            .onTapGesture { sequence.skipMemories(at: Date.now.timeIntervalSinceReferenceDate) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("思い出の写真が\(memories.count)枚、浮かんでいます")
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("手紙へ進みます")
            .accessibilityIdentifier("memory-cloud")
        }
    }

    // MARK: - 手紙

    @ViewBuilder
    private var letter: some View {
        if sequence.phase >= .rise {
            let flight = LetterFlight.at(sequence.letterElapsed)
            LetterView(box: content, photo: photo, memories: memories, revealed: sequence.letterElapsed >= 2.9)
                .shadow(color: .black.opacity(0.16), radius: 24, y: 16)
                .padding(.horizontal, 16)
                .padding(.top, 64)
                .padding(.bottom, 12)
                .rotation3DEffect(.degrees(flight.tilt), axis: (x: 1, y: 0, z: 0), perspective: 0.4)
                .scaleEffect(flight.scale)
                .offset(y: flight.y)
                .opacity(flight.opacity)
                .transition(.opacity)
        }
    }

    private var controls: some View {
        HStack {
            Button("閉じる", systemImage: "xmark") { dismiss() }
            Spacer()
            if sequence.phase == .read {
                Button("カードを保存", systemImage: isSaved ? "checkmark" : "square.and.arrow.down") { isSaving = true }
                    .contentTransition(.symbolEffect(.replace))
                    .sensoryFeedback(.success, trigger: isSaved) { _, isSaved in isSaved }
            }
            if box.origin == .received && box.shareCode != nil && sequence.phase == .read {
                Button("この箱を通報", systemImage: "exclamationmark.bubble") { isReporting = true }
            }
            if box.origin == .created && sequence.phase == .read {
                Button("送る", systemImage: "paperplane") { isSending = true }
            }
        }
        .labelStyle(.iconOnly)
        .overlay {
            if isSaved {
                Text("写真に保存しました").font(.subheadline.weight(.semibold)).transition(.opacity)
            }
        }
        .foregroundStyle(isBright ? .black : .white)
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .controlSize(.large)
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .frame(maxHeight: .infinity, alignment: .top)
        .opacity(sequence.phase > .charging && sequence.phase < .read ? 0 : 1)
        .animation(.easeInOut(duration: 0.4), value: sequence.phase)
    }

    // MARK: - 進行

    private func prepare() async {
        preparation = .loading
        do {
            let prepared = try await store.prepareForOpening(box)
            self.prepared = prepared
            photo = store.photoURL(for: prepared, thumbnail: false).flatMap { UIImage(contentsOfFile: $0.path) }
            memories = store.memoryURLs(for: prepared).compactMap { UIImage(contentsOfFile: $0.path) }
            sequence.memoryCount = memories.count
            preparation = .ready
        } catch {
            preparation = .failed(openingMessage(for: error))
        }
    }

    private func markOpened() {
        do {
            try store.markOpened(content)
        } catch {
            Logger(subsystem: "com.mn329.okuribako", category: "open").error("開封を記録できません: \(error)")
        }
    }
}
