import SwiftUI

/// 写真アプリに残すための 1 枚。画面の手紙とは別に、記念のカードとして組む
struct SavedCard: View {
    let box: Box
    let photo: UIImage?
    let memories: [UIImage]

    private var style: LetterStyle { box.letter ?? LetterStyle() }
    private var paper: LetterPaper { style.paper }

    var body: some View {
        VStack(spacing: 0) {
            hero
            VStack(spacing: 0) {
                CardHeading(box: box)
                if !box.message.isEmpty { message }
                if !memories.isEmpty { album }
                // 余った高さは、写真があれば本文の下に、なければ上の色の面に回す
                if photo != nil { Spacer(minLength: 28) }
                CardFooter(box: box).padding(.top, photo == nil ? 28 : 0)
            }
            .padding(.horizontal, 28)
            .padding(.top, 28)
            .padding(.bottom, 20)
        }
        // 短い手紙でも、縦長のカードの形を保つ
        .frame(maxWidth: .infinity, minHeight: 460)
        .background(paper.color)
        .clipShape(.rect(cornerRadius: 10))
        // まとめてから影を付ける。文字や写真の 1 つずつには付けない
        .compositingGroup()
        .shadow(color: .black.opacity(0.14), radius: 10, y: 5)
        .padding(24)
        .background {
            // 文字に重ならないよう、カードのまわりにだけ舞わせる
            paper.desk.overlay { EffectFrame(effect: style.effect, isOnLight: !paper.isDark, elapsed: 8) }
        }
        .foregroundStyle(paper.ink)
        .environment(\.colorScheme, paper.isDark ? .dark : .light)
        // 画像の大きさは、端末の文字サイズの設定で変えない
        .environment(\.dynamicTypeSize, .large)
    }

    @ViewBuilder
    private var hero: some View {
        if let photo {
            Image(uiImage: photo).resizable().scaledToFit().frame(maxWidth: .infinity)
        } else {
            LinearGradient(colors: [box.color.meshColors[0], box.color.base, box.color.meshColors[6]], startPoint: .topLeading, endPoint: .bottomTrailing)
                .frame(minHeight: 170, maxHeight: .infinity)
                .overlay { Image(systemName: "gift.fill").font(.system(size: 56)).foregroundStyle(.white) }
        }
    }

    private var message: some View {
        // 短い言葉は中央に、長い手紙は読みやすいように左にそろえる
        let lines = box.message.split(separator: "\n", omittingEmptySubsequences: false)
        let isShort = lines.count <= 6 && lines.allSatisfy { $0.count <= 17 }
        return Text(box.message)
            .font(style.font.body)
            .lineSpacing(9)
            .multilineTextAlignment(isShort ? .center : .leading)
            // 色の面や余白に押されて、途中で省かれないようにする
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: isShort ? .center : .leading)
            .padding(.top, 20)
    }

    private var album: some View {
        VStack(spacing: 6) {
            ForEach(Self.rows(for: memories.count), id: \.self) { row in
                HStack(spacing: 6) {
                    ForEach(row, id: \.self) { index in
                        Color.clear
                            .aspectRatio(row.count == 1 ? 4 / 3 : 1, contentMode: .fit)
                            .overlay { Image(uiImage: memories[index]).resizable().scaledToFill() }
                            .clipShape(.rect(cornerRadius: 6))
                    }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 28)
    }

    /// 段ごとの写真の番号。どの段も端までそろえる
    static func rows(for count: Int) -> [Range<Int>] {
        guard count > 3 else { return count > 0 ? [0..<count] : [] }
        return [0..<count / 2, count / 2..<count]
    }
}

/// ストーリーズ用の 1 枚。上下は Instagram の表示と重なるので、カードは真ん中に収める
struct StoryCard {
    static let size = CGSize(width: 360, height: 640)
    static let cardWidth = 292.0
    static let maxCardHeight = 460.0
    /// これより縮めると、文字が読みにくい
    static let minScale = 0.62

    let box: Box
    let photo: UIImage?
    let memories: [UIImage]
    /// 長い手紙は、広く組んでから縮める。行が減るので、細いまま縮めるより文字が大きい
    var width = cardWidth

    private var style: LetterStyle { box.letter ?? LetterStyle() }
    private var paper: LetterPaper { style.paper }

    /// 中身に合わせた、もとの大きさのカード
    var card: some View {
        VStack(spacing: 0) {
            hero
            VStack(spacing: 14) {
                CardHeading(box: box)
                if !box.message.isEmpty {
                    Text(box.message).font(style.font.body).lineSpacing(6).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
                if !memories.isEmpty { album }
                CardFooter(box: box)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 18)
        }
        .frame(width: width)
        .fixedSize(horizontal: false, vertical: true)
        .background(paper.color)
        .clipShape(.rect(cornerRadius: 14))
        .compositingGroup()
        .shadow(color: .black.opacity(0.16), radius: 14, y: 6)
        .foregroundStyle(paper.ink)
        .environment(\.colorScheme, paper.isDark ? .dark : .light)
        .environment(\.dynamicTypeSize, .large)
    }

    func page(scale: Double) -> some View {
        card
            .scaleEffect(scale)
            .frame(width: Self.size.width, height: Self.size.height)
            .background { paper.desk.overlay { EffectFrame(effect: style.effect, isOnLight: !paper.isDark, elapsed: 8) } }
    }

    @ViewBuilder
    private var hero: some View {
        let height = memories.isEmpty ? 190.0 : 150
        if let photo {
            // 縦長の写真も切らずに見せ、余った横はぼかした写真で埋める
            Color.clear.frame(height: height)
                .overlay { Image(uiImage: photo).resizable().scaledToFill().blur(radius: 18).opacity(0.6) }
                .clipped()
                .overlay { Image(uiImage: photo).resizable().scaledToFit() }
        } else {
            LinearGradient(colors: [box.color.meshColors[0], box.color.base, box.color.meshColors[6]], startPoint: .topLeading, endPoint: .bottomTrailing)
                .frame(height: height - 30)
                .overlay { Image(systemName: "gift.fill").font(.system(size: 48)).foregroundStyle(.white) }
        }
    }

    /// 何枚でも 1 段に並べる
    private var album: some View {
        let count = Double(memories.count), side = min(96, (width - 44 - 4 * (count - 1)) / count)
        return HStack(spacing: 4) {
            ForEach(memories.indices, id: \.self) { index in
                Image(uiImage: memories[index]).resizable().scaledToFill()
                    .frame(width: side, height: side)
                    .clipShape(.rect(cornerRadius: 5))
            }
        }
    }
}

private struct CardHeading: View {
    let box: Box

    var body: some View {
        VStack(spacing: 14) {
            Text(box.title).font((box.letter ?? LetterStyle()).font.title).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                line
                Image(systemName: "gift.fill").font(.system(size: 11))
                line
            }
            .foregroundStyle(box.color.base)
        }
    }

    private var line: some View { Capsule().frame(width: 36, height: 1.5) }
}

private struct CardFooter: View {
    let box: Box

    var body: some View {
        VStack(spacing: 4) {
            if let sender = box.senderName { Text("\(sender)さんから").font((box.letter ?? LetterStyle()).font.headline) }
            Text("\((box.openedAt ?? .now).formatted(.dateTime.year().month().day().locale(Locale(identifier: "ja_JP"))))　おくりばこ")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
