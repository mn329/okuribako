import SwiftUI

/// 開ける日を待たずに、開けたあとの見た目を確かめる
struct LetterPreview: View {
    let box: Box
    let photo: UIImage?
    let memories: [UIImage]

    @Environment(\.dismiss) private var dismiss
    @State private var isRevealed = false

    private var paper: LetterPaper { box.letter?.paper ?? .cream }

    var body: some View {
        ZStack(alignment: .top) {
            paper.desk.ignoresSafeArea()
            LetterView(box: box, photo: photo, memories: memories, revealed: isRevealed)
                .shadow(color: .black.opacity(0.16), radius: 24, y: 16)
                .padding(.horizontal, 16)
                .padding(.top, 64)
                .padding(.bottom, 12)
            EffectView(effect: box.letter?.effect ?? .none, isOnLight: !paper.isDark).ignoresSafeArea()
            HStack {
                Button("プレビューを閉じる", systemImage: "xmark") { dismiss() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
                Spacer()
            }
            .overlay { Text("プレビュー").font(.headline) }
            .foregroundStyle(paper.ink)
            .padding(.horizontal, 16)
            .padding(.top, 4)
        }
        .preferredColorScheme(paper.isDark ? .dark : .light)
        .onAppear { isRevealed = true }
    }
}
