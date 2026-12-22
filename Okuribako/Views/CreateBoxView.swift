import PhotosUI
import SwiftUI

struct CreateBoxView: View {
    var onSaved: () -> Void

    static let titleLimit = 40
    static let messageLimit = 2000

    @Environment(BoxStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var message = ""
    @State private var openDate = Calendar.current.startOfDay(for: .now)
    @State private var color = BoxColor.red
    @State private var pickerItem: PhotosPickerItem?
    @State private var photo: ProcessedPhoto?
    @State private var isLoadingPhoto = false
    @State private var isConfirmingDiscard = false
    @State private var errorMessage: String?

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var hasDraft: Bool { !title.isEmpty || !message.isEmpty || photo != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    preview.frame(maxWidth: .infinity)
                }
                .listRowBackground(Color.clear)

                Section {
                    TextField("タイトル", text: $title)
                        .onChange(of: title) { title = String(title.prefix(Self.titleLimit)) }
                    TextField("メッセージ", text: $message, axis: .vertical)
                        .lineLimit(4...10)
                        .onChange(of: message) { message = String(message.prefix(Self.messageLimit)) }
                } footer: {
                    if message.count >= Self.messageLimit { Text("メッセージは\(Self.messageLimit)文字までです") }
                }

                Section {
                    photoRow
                    DatePicker("開ける日", selection: $openDate, in: Calendar.current.startOfDay(for: .now)..., displayedComponents: .date)
                        .environment(\.locale, Locale(identifier: "ja_JP"))
                }

                Section("箱の色") { colorPicker }
            }
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("新しい箱")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル", systemImage: "xmark", role: .cancel) {
                        if hasDraft { isConfirmingDiscard = true } else { dismiss() }
                    }
                    .confirmationDialog("書きかけの箱があります", isPresented: $isConfirmingDiscard, titleVisibility: .visible) {
                        Button("入力した内容を破棄", role: .destructive) { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存", systemImage: "checkmark", action: save)
                        .disabled(trimmedTitle.isEmpty || isLoadingPhoto)
                }
            }
        }
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled(hasDraft)
        .task(id: pickerItem) { await loadPhoto() }
        .alert("うまくいきませんでした", isPresented: Binding(presenting: $errorMessage)) {} message: {
            Text(errorMessage ?? "")
        }
    }

    private var preview: some View {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: openDate).day ?? 0
        return BoxCardView(title: trimmedTitle, color: color, status: days > 0 ? .waiting(days: days) : .ready, label: "つくった箱")
            .frame(width: 250, height: 330)
            .scaleEffect(0.72)
            .frame(width: 180, height: 238)
            .animation(.default, value: color)
            .animation(.default, value: openDate)
    }

    @ViewBuilder
    private var photoRow: some View {
        PhotosPicker(selection: $pickerItem, matching: .images) {
            HStack {
                Text("写真").foregroundStyle(.white)
                Spacer()
                if isLoadingPhoto {
                    ProgressView()
                } else if let photo, let image = UIImage(data: photo.thumb) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 52, height: 52)
                        .clipShape(.rect(cornerRadius: 10))
                        .accessibilityLabel("選んだ写真")
                } else {
                    Text("選択")
                }
            }
        }
        .accessibilityIdentifier("photo-picker")
        if photo != nil {
            Button("写真を外す", role: .destructive) {
                pickerItem = nil
                photo = nil
            }
        }
    }

    private var colorPicker: some View {
        HStack(spacing: 16) {
            ForEach(BoxColor.allCases, id: \.self) { option in
                Button {
                    color = option
                } label: {
                    Circle()
                        .fill(LinearGradient(colors: [option.meshColors[0], option.base], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 34, height: 34)
                        .padding(4)
                        .overlay { Circle().strokeBorder(.white, lineWidth: option == color ? 2.5 : 0) }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.name)
                .accessibilityAddTraits(option == color ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func loadPhoto() async {
        guard let pickerItem else {
            isLoadingPhoto = false
            return
        }
        isLoadingPhoto = true
        // 選び直しで取り消されたときは、次の読み込みが続いているので触らない
        defer { if !Task.isCancelled { isLoadingPhoto = false } }
        do {
            guard let data = try await pickerItem.loadTransferable(type: Data.self) else { throw ImageProcessorError.unreadable }
            let processed = try await ImageProcessor.process(data)
            guard !Task.isCancelled else { return }
            photo = processed
        } catch {
            guard !Task.isCancelled else { return }
            self.pickerItem = nil
            photo = nil
            errorMessage = userMessage(for: error)
        }
    }

    private func save() {
        let box = Box(
            title: trimmedTitle, message: message, openDate: Calendar.current.startOfDay(for: openDate),
            color: color, origin: .created, createdAt: .now
        )
        do {
            try store.add(box, photo: photo)
            dismiss()
            onSaved()
        } catch {
            errorMessage = userMessage(for: error)
        }
    }
}
