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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sequence = OpeningSequence()
    @State private var preparation = Preparation.loading
    @State private var prepared: Box?
    @State private var photo: UIImage?
    @State private var memories: [UIImage] = []
    @State private var isSending = false
    @State private var isSaved = false

    private var content: Box { prepared ?? box }
    private var style: LetterStyle { content.letter ?? LetterStyle() }
    /// 明るい便箋を読んでいる
    private var isBright: Bool { sequence.phase == .read && !style.paper.isDark }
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
            if sequence.phase >= .hinge { EffectView(effect: style.effect, isOnLight: isLetterArriving && !style.paper.isDark).ignoresSafeArea() }
            controls
        }
        .preferredColorScheme(isBright ? .light : .dark)
        .background { ticker }
        .task { await prepare() }
        .onChange(of: sequence.phase) { _, phase in
            if phase == .untie && reduceMotion { withAnimation(.easeInOut(duration: 0.6)) { sequence.finish() } }
            if phase == .read { markOpened() }
        }
        .sensoryFeedback(trigger: sequence.phase) { _, phase in
            switch phase {
            case .untie: .impact(weight: .medium)
            case .hinge: .success
            case .read: .impact(flexibility: .soft)
            default: nil
            }
        }
        .sensoryFeedback(trigger: Int(sequence.holdProgress * 4)) { _, quarter in
            (1...3).contains(quarter) ? .impact(weight: .light) : nil
        }
        .sheet(isPresented: $isSending) { SendBoxView(box: content) }
    }

    // MARK: - 背景と箱

    private var background: some View {
        ZStack {
            RadialGradient(colors: [Color(hex: 0x2A1A2E), .night], center: .init(x: 0.5, y: 0.42), startRadius: 0, endRadius: 420)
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
            stage
            Spacer(minLength: 0)
            hint.padding(.bottom, 40)
        }
    }

    private var stage: some View {
        ZStack {
            HoldRing(progress: sequence.holdProgress)
                .opacity(sequence.phase >= .untie ? 0 : 1)
                .animation(.easeOut(duration: 0.4), value: sequence.phase >= .untie)
                .offset(y: 104)
            // 開いたふたが上で切れないよう、描画だけ枠より大きくとる
            GiftBoxScene(color: box.color, phase: sequence.phase, holdProgress: sequence.holdProgress)
                .frame(height: 700)
                .frame(height: 440)
            LightBeam(isOn: sequence.phase >= .hinge && !reduceMotion)
        }
        .frame(height: 440)
        .contentShape(.rect)
        .onLongPressGesture(minimumDuration: .infinity, maximumDistance: 80) {} onPressingChanged: { isPressing in
            if isPressing { press() } else { sequence.release() }
        }
        .accessibilityElement()
        .accessibilityLabel("贈り物の箱")
        .accessibilityHint(preparation == .ready ? "開けます" : "")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("gift-box")
        .accessibilityAction { openAtOnce() }
        .accessibilityHidden(sequence.phase >= .memories)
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
                    .foregroundStyle(.white.opacity(0.6))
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
                SaveLetterButton(box: content, photo: photo, memories: memories, isSaved: $isSaved)
            }
            if box.origin == .created && sequence.phase == .read {
                Button("送る", systemImage: "square.and.arrow.up") { isSending = true }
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

    private var ticker: some View {
        TimelineView(.animation(paused: !sequence.isRunning)) { timeline in
            Color.clear.onChange(of: timeline.date) { _, date in
                sequence.tick(at: date.timeIntervalSinceReferenceDate)
            }
        }
        .accessibilityHidden(true)
    }

    private func press() {
        guard preparation == .ready else { return }
        sequence.press(at: Date.now.timeIntervalSinceReferenceDate)
    }

    /// VoiceOver など、長押しできない人向け
    private func openAtOnce() {
        guard preparation == .ready, sequence.phase <= .charging else { return }
        if reduceMotion {
            withAnimation(.easeInOut(duration: 0.6)) { sequence.finish() }
        } else {
            sequence.replay(at: Date.now.timeIntervalSinceReferenceDate)
        }
    }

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

/// 長押しで満ちていく、床の光の輪
private struct HoldRing: View {
    let progress: Double

    var body: some View {
        ZStack {
            Ellipse()
                .fill(RadialGradient(colors: [.black.opacity(0.6), .clear], center: .center, startRadius: 0, endRadius: 150))
                .scaleEffect(1.1)
            Circle().stroke(.white.opacity(0.12), lineWidth: 4)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(Color(hex: 0xFFE6A8), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: Color(hex: 0xFFD36B), radius: 8)
        }
        .frame(width: 310, height: 310)
        .scaleEffect(y: 0.4)
        .frame(height: 124)
    }
}

/// ふたが開いたときに立つ光の柱
private struct LightBeam: View {
    let isOn: Bool

    var body: some View {
        RadialGradient(
            colors: [Color(hex: 0xFFF0BE).opacity(0.9), Color(hex: 0xFFD26E).opacity(0.3), .clear],
            center: .init(x: 0.5, y: 0.8), startRadius: 0, endRadius: 250
        )
        .frame(width: 300, height: 330)
        .mask(LinearGradient(colors: [.clear, .white, .white, .clear], startPoint: .leading, endPoint: .trailing))
        .mask(LinearGradient(stops: [.init(color: .white, location: 0.75), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
        .scaleEffect(y: isOn ? 1 : 0.2, anchor: .bottom)
        .opacity(isOn ? 0.85 : 0)
        .blendMode(.plusLighter)
        .offset(y: -100)
        .animation(.easeOut(duration: 0.7), value: isOn)
        .allowsHitTesting(false)
    }
}
