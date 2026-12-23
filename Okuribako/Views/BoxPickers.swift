import SwiftUI

/// 用途に合わせたひな形を選ぶ。自分で書いたところは変えない
struct TemplatePicker: View {
    @Binding var draft: BoxDraft
    @Binding var template: BoxTemplate?

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(BoxTemplate.all) { option in
                    Button {
                        withAnimation {
                            draft = option.apply(to: draft, replacing: template, now: .now, calendar: .current)
                            template = option
                        }
                    } label: {
                        Chip(name: option.name, symbol: option.symbol, isSelected: option == template)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(option == template ? .isSelected : [])
                }
            }
            .padding(.horizontal, 4)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }
}

struct BoxColorPicker: View {
    @Binding var color: BoxColor

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 12) {
            ForEach(BoxColor.allCases, id: \.self) { option in
                Button {
                    color = option
                } label: {
                    Circle()
                        .fill(LinearGradient(colors: [option.meshColors[0], option.base], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 34, height: 34)
                        .padding(4)
                        .overlay { Circle().strokeBorder(Color.brand, lineWidth: option == color ? 2.5 : 0) }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.name)
                .accessibilityAddTraits(option == color ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }
}

/// 横に並ぶ選択肢の 1 つ
struct Chip: View {
    let name: String
    let symbol: String
    let isSelected: Bool

    var body: some View {
        Label(name, systemImage: symbol)
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .foregroundStyle(isSelected ? .white : .primary)
            .background(isSelected ? Color.brand : .white, in: .capsule)
            .overlay { Capsule().strokeBorder(.primary.opacity(isSelected ? 0 : 0.12)) }
    }
}
