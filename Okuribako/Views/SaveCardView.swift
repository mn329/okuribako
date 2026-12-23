import SwiftUI

/// 保存する画像を見せて、確かめてから写真アプリに残すか、ほかのアプリに渡す
struct SaveCardView: View {
    let box: Box
    let photo: UIImage?
    let memories: [UIImage]
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var format = LetterImage.Format.card
    /// 切り替えて戻したときに、作り直さない
    @State private var made: [LetterImage.Format: (image: UIImage, file: URL)] = [:]
    @State private var isWorking = false
    @State private var errorMessage: String?

    private var image: UIImage? { made[format]?.image }
    private var file: URL? { made[format]?.file }

    var body: some View {
        NavigationStack {
            ScrollView {
                Picker("画像の形", selection: $format) {
                    Text("カード").tag(LetterImage.Format.card)
                    Text("ストーリーズ").tag(LetterImage.Format.story)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 36)
                .padding(.top, 12)
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(.rect(cornerRadius: 12))
                        .shadow(color: .black.opacity(0.18), radius: 18, y: 10)
                        .accessibilityLabel("保存する画像")
                        .padding(.horizontal, format == .story ? 72 : 36)
                        .padding(.vertical, 20)
                    if format == .story {
                        Text("「共有」から Instagram を選べます。長い手紙は途中までになります。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                            .padding(.bottom, 20)
                    }
                } else {
                    ProgressView("画像を作っています").frame(maxWidth: .infinity).padding(.top, 160)
                }
            }
            .frame(maxWidth: .infinity)
            .background(Color.paper)
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 12) {
                    if let image, let file {
                        ShareLink(item: file, preview: SharePreview(box.title, image: Image(uiImage: image))) {
                            Label("共有", systemImage: "square.and.arrow.up").bold().padding(.horizontal, 8)
                        }
                        .buttonStyle(.glass)
                    }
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
        .task(id: format) {
            guard made[format] == nil else { return }
            let format = format
            // 先に画面を出してから作る
            guard (try? await Task.sleep(for: .milliseconds(50))) != nil else { return }
            do {
                let rendered = try LetterImage.render(box: box, photo: photo, memories: memories, format: format)
                made[format] = (rendered, try LetterImage.file(for: rendered, format: format))
            } catch {
                errorMessage = userMessage(for: error)
            }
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
