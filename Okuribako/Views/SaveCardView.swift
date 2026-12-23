import SwiftUI

/// 保存する画像を見せて、確かめてから写真アプリに残すか、ほかのアプリに渡す
struct SaveCardView: View {
    let box: Box
    let photo: UIImage?
    let memories: [UIImage]
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var file: URL?
    @State private var isWorking = false
    @State private var isSharing = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(.rect(cornerRadius: 12))
                        .shadow(color: .black.opacity(0.18), radius: 18, y: 10)
                        .accessibilityLabel("保存する画像")
                        .padding(.horizontal, 56)
                        .padding(.vertical, 20)
                } else {
                    ProgressView("画像を作っています").frame(maxWidth: .infinity).padding(.top, 160)
                }
            }
            .frame(maxWidth: .infinity)
            .background(Color.paper)
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 12) {
                    Button { isSharing = true } label: {
                        Label("共有", systemImage: "square.and.arrow.up").bold().padding(.horizontal, 8)
                    }
                    .buttonStyle(.glass)
                    .disabled(image == nil)
                    Button { Task { await save() } } label: {
                        Label("写真に保存", systemImage: "square.and.arrow.down").bold().frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(file == nil || isWorking)
                }
                .controlSize(.large)
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
            }
            .navigationTitle("保存・共有")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("やめる", systemImage: "xmark", role: .cancel) { dismiss() }
                }
            }
        }
        .tint(.brand)
        .preferredColorScheme(.light)
        .task {
            // 先に画面を出してから作る
            guard (try? await Task.sleep(for: .milliseconds(50))) != nil else { return }
            do {
                let rendered = try LetterImage.render(box: box, photo: photo, memories: memories)
                file = try LetterImage.file(for: rendered)
                image = rendered
            } catch {
                errorMessage = userMessage(for: error)
            }
        }
        .sheet(isPresented: $isSharing) {
            if let image { ShareSheet(image: image).presentationDetents([.medium, .large]).ignoresSafeArea() }
        }
        .alert("うまくいきませんでした", isPresented: Binding(presenting: $errorMessage)) {} message: {
            Text(errorMessage ?? "")
        }
    }

    private func save() async {
        guard let file, !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            try await LetterImage.save(file)
            dismiss()
            onSaved()
        } catch {
            errorMessage = userMessage(for: error)
        }
    }
}

/// 画像そのものを渡す共有シート。ファイルの場所を渡す `ShareLink` だと、Instagram が受け取れないことがある
private struct ShareSheet: UIViewControllerRepresentable {
    let image: UIImage

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [image], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
