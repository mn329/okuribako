import SwiftUI

/// 長押しで開く箱。開封画面とチュートリアルで使う
struct GiftStage: View {
    let color: BoxColor
    let sequence: OpeningSequence
    var isReady = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            HoldRing(progress: sequence.holdProgress)
                .opacity(sequence.phase >= .untie ? 0 : 1)
                .animation(.easeOut(duration: 0.4), value: sequence.phase >= .untie)
                .offset(y: 104)
            // 開いたふたが上で切れないよう、描画だけ枠より大きくとる
            GiftBoxScene(color: color, phase: sequence.phase, holdProgress: sequence.holdProgress)
                .frame(height: 700)
                .frame(height: 440)
            LightBeam(isOn: sequence.phase >= .hinge && !reduceMotion)
        }
        .frame(height: 440)
        .contentShape(.rect)
        .onLongPressGesture(minimumDuration: .infinity, maximumDistance: 80) {} onPressingChanged: { isPressing in
            if !isPressing {
                sequence.release()
            } else if isReady {
                sequence.press(at: Date.now.timeIntervalSinceReferenceDate)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("贈り物の箱")
        .accessibilityHint(isReady ? "開けます" : "")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("gift-box")
        .accessibilityAction { openAtOnce() }
        .accessibilityHidden(sequence.phase >= .memories)
        .background { ticker }
        .onChange(of: sequence.phase) { _, phase in
            if phase == .untie && reduceMotion { withAnimation(.easeInOut(duration: 0.6)) { sequence.finish() } }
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
    }

    private var ticker: some View {
        TimelineView(.animation(paused: !sequence.isRunning)) { timeline in
            Color.clear.onChange(of: timeline.date) { _, date in
                sequence.tick(at: date.timeIntervalSinceReferenceDate)
            }
        }
        .accessibilityHidden(true)
    }

    /// VoiceOver など、長押しできない人向け
    private func openAtOnce() {
        guard isReady, sequence.phase <= .charging else { return }
        if reduceMotion {
            withAnimation(.easeInOut(duration: 0.6)) { sequence.finish() }
        } else {
            sequence.replay(at: Date.now.timeIntervalSinceReferenceDate)
        }
    }
}

/// 長押しで満ちていく、床の光の輪
private struct HoldRing: View {
    let progress: Double

    var body: some View {
        ZStack {
            Ellipse()
                .fill(RadialGradient(colors: [Color(hex: 0x8A4B3A).opacity(0.4), .clear], center: .center, startRadius: 0, endRadius: 150))
                .scaleEffect(1.1)
            Circle().stroke(Color(hex: 0x8A4B3A).opacity(0.18), lineWidth: 4)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(Color(hex: 0xF5A623), style: StrokeStyle(lineWidth: 5, lineCap: .round))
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
