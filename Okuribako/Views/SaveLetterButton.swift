import SwiftUI

/// 手紙を 1 枚の画像にして、写真アプリに残すボタン
struct SaveLetterButton: View {
    let box: Box
    let photo: UIImage?
    let memories: [UIImage]
    /// 保存した直後の数秒だけ true
    @Binding var isSaved: Bool

    @State private var isWorking = false
    @State private var errorMessage: String?

    var body: some View {
        Button("カードを保存", systemImage: isSaved ? "checkmark" : "square.and.arrow.down") {
            Task { await save() }
        }
        .contentTransition(.symbolEffect(.replace))
        .disabled(isWorking)
        .sensoryFeedback(.success, trigger: isSaved) { _, isSaved in isSaved }
        .alert("保存できませんでした", isPresented: Binding(presenting: $errorMessage)) {} message: {
            Text(errorMessage ?? "")
        }
    }

    private func save() async {
        // 終わるまでと、「保存しました」が出ている間は、二重に保存しない
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            try await LetterImage.save(LetterImage.render(box: box, photo: photo, memories: memories))
            withAnimation { isSaved = true }
            try? await Task.sleep(for: .seconds(3))
            withAnimation { isSaved = false }
        } catch {
            errorMessage = userMessage(for: error)
        }
    }
}
