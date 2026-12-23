import SwiftUI

/// 開けたあとのカードの便箋・書体・演出を選ぶ。フォームの行として並ぶ
struct LetterDesigner: View {
    let title: String
    let message: String
    @Binding var letter: LetterStyle
    let onPreview: () -> Void

    @ViewBuilder
    var body: some View {
        sample
        paperPicker
        Picker("書体", selection: $letter.font) {
            ForEach(LetterFont.allCases, id: \.self) { Text($0.name) }
        }
        .pickerStyle(.segmented)
        effectPicker
    }

    private var sample: some View {
        Button { onPreview() } label: {
            VStack(alignment: .leading, spacing: 8) {
                Text(title.isEmpty ? "タイトル" : title).font(letter.font.title).lineLimit(1)
                Text(message.isEmpty ? "ここにメッセージが入ります。" : message)
                    .font(letter.font.body)
                    .lineLimit(2, reservesSpace: true)
            }
            .multilineTextAlignment(.leading)
            .foregroundStyle(letter.paper.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .background(letter.paper.color)
            .overlay { EffectView(effect: letter.effect, isOnLight: !letter.paper.isDark, head: 5).id(letter.effect) }
            .clipShape(.rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("開けたあとのカードを見る")
        .accessibilityIdentifier("letter-sample")
    }

    private var paperPicker: some View {
        HStack {
            ForEach(LetterPaper.allCases, id: \.self) { option in
                let isSelected = option == letter.paper
                Button { letter.paper = option } label: {
                    VStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(option.color)
                            .strokeBorder(option.desk, lineWidth: 4)
                            .frame(width: 38, height: 48)
                            .padding(4)
                            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Color.brand, lineWidth: isSelected ? 2.5 : 0) }
                        Text(option.name).font(.caption2).foregroundStyle(isSelected ? .primary : .secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("便箋 \(option.name)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }

    private var effectPicker: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(OpeningEffect.allCases, id: \.self) { option in
                    let isSelected = option == letter.effect
                    Button { letter.effect = option } label: {
                        Chip(name: option.name, symbol: option.symbol, isSelected: isSelected)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("演出 \(option.name)")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }
}
