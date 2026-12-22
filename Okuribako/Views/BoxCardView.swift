import SwiftUI

/// 箱 1 つ分の大きなカード。一覧と、作成画面のプレビューで使う
struct BoxCardView: View {
    enum Status: Equatable {
        case waiting(days: Int)
        case openDate(Date)
        case ready
        case opened
    }

    var title: String
    var color: BoxColor
    var status: Status
    var label: String
    var isAnimated = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            Text(label)
                .font(.caption.bold())
                .opacity(0.75)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 12)
            Image(systemName: "gift.fill")
                .font(.system(size: 84))
                .shadow(color: .black.opacity(0.3), radius: 14, y: 10)
            Spacer(minLength: 16)
            Text(title.isEmpty ? "タイトル" : title)
                .font(.system(.title2, design: .serif, weight: .bold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .opacity(title.isEmpty ? 0.5 : 1)
            statusView
                .padding(.top, 14)
        }
        .foregroundStyle(.white)
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { background }
        .clipShape(.rect(cornerRadius: 34))
        .accessibilityElement(children: .combine)
    }

    private var statusView: some View {
        VStack(spacing: 2) {
            headline
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(caption)
                .font(.footnote.weight(.semibold))
                .opacity(0.85)
                .contentTransition(.opacity)
        }
        .frame(height: 84)
    }

    private var headline: Text {
        switch status {
        case .waiting(let days):
            let unit = Text("日").font(.title2.bold())
            return Text("\(Text("\(days)").font(.system(size: 54, weight: .heavy)).monospacedDigit())\(unit)")
        case .openDate(let date):
            return Text(date.formatted(.monthDay)).font(.system(size: 40, weight: .heavy))
        case .ready:
            return Text("きょう").font(.system(size: 40, weight: .heavy))
        case .opened:
            return Text("ひらいた箱").font(.system(size: 30, weight: .heavy))
        }
    }

    private var caption: String {
        switch status {
        case .waiting: "開ける日まで"
        case .openDate: "に開けられます"
        case .ready: "タップして開ける"
        case .opened: "タップしてもう一度読む"
        }
    }

    private var background: some View {
        ZStack {
            TimelineView(.animation(minimumInterval: 1 / 20, paused: reduceMotion || !isAnimated)) { context in
                MeshGradient(
                    width: 3, height: 3,
                    points: Self.meshPoints(at: context.date.timeIntervalSinceReferenceDate),
                    colors: color.meshColors
                )
            }
            ribbon
        }
    }

    private var ribbon: some View {
        LinearGradient(colors: [.white.opacity(0.10), .white.opacity(0.24), .white.opacity(0.10)], startPoint: .leading, endPoint: .trailing)
            .frame(width: 34)
    }

    private static func meshPoints(at time: TimeInterval) -> [SIMD2<Float>] {
        let a = Float(sin(time * 0.5)) * 0.14
        let b = Float(cos(time * 0.37)) * 0.14
        return [
            [0, 0], [0.5 + a, 0], [1, 0],
            [0, 0.5 + b], [0.5 + b, 0.5 + a], [1, 0.5 - a],
            [0, 1], [0.5 - b, 1], [1, 1],
        ]
    }
}

extension FormatStyle where Self == Date.FormatStyle {
    /// 「12月25日」
    static var monthDay: Date.FormatStyle {
        Date.FormatStyle(locale: Locale(identifier: "ja_JP")).month(.defaultDigits).day()
    }
}

#Preview {
    BoxCardView(title: "3日後のおたのしみ", color: .green, status: .waiting(days: 3), label: "とどいた箱")
        .frame(width: 290, height: 440)
        .preferredColorScheme(.dark)
}
