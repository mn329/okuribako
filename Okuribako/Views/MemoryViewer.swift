import SwiftUI

struct MemoryIndex: Identifiable {
    let id: Int
}

/// 思い出の写真を、1 枚ずつ大きく見る
struct MemoryViewer: View {
    let images: [UIImage]
    @State var index: Int

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        TabView(selection: $index) {
            ForEach(images.indices, id: \.self) { index in
                Image(uiImage: images[index])
                    .resizable()
                    .scaledToFit()
                    .padding(.horizontal, 12)
                    .accessibilityLabel("思い出の写真 \(index + 1)")
                    .tag(index)
            }
        }
        .tabViewStyle(.page)
        .background(Color.night)
        .overlay(alignment: .topLeading) {
            Button("閉じる", systemImage: "xmark") { dismiss() }
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .padding(.horizontal, 16)
                .padding(.top, 4)
        }
        .preferredColorScheme(.dark)
    }
}
