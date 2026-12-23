import PhotosUI
import SwiftUI

struct CreateBoxView: View {
    /// 贈る相手が決まっているとき
    var recipient: Friend?
    var onSaved: (Box) -> Void

    static let titleLimit = 40
    static let messageLimit = 2000

    @Environment(BoxStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var draft = BoxDraft(openDate: Calendar.current.startOfDay(for: .now))
    @State private var template: BoxTemplate?
    @State private var pickerItem: PhotosPickerItem?
    @State private var photo: ProcessedPhoto?
    @State private var isLoadingPhoto = false
    @State private var memoryItems: [PhotosPickerItem] = []
    @State private var memories: [Memory] = []
    @State private var isLoadingMemories = false
    @State private var isConfirmingDiscard = false
    @State private var isPreviewing = false
    @State private var errorMessage: String?
    @FocusState private var focus: Field?

    private enum Field { case title, message }

    private var canSave: Bool { !trimmedTitle.isEmpty && !isLoadingPhoto && !isLoadingMemories }
    private var trimmedTitle: String { draft.title.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// ひな形を選んだだけで、まだ何も書いていなければ false
    private var hasDraft: Bool {
        (!draft.title.isEmpty && draft.title != template?.title)
            || (!draft.message.isEmpty && draft.message != template?.message)
            || photo != nil || !memories.isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                Form {
                    Section {
                        preview.frame(maxWidth: .infinity)
                    }
                    .listRowBackground(Color.clear)

                    Section("テンプレート") { TemplatePicker(draft: $draft, template: $template) }
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)

                    Section {
                        TextField("タイトル", text: $draft.title)
                            .focused($focus, equals: .title)
                            .id(Field.title)
                            .submitLabel(.next)
                            .onSubmit { focus = .message }
                            .onChange(of: draft.title) { draft.title = String(draft.title.prefix(Self.titleLimit)) }
                        TextField("メッセージ", text: $draft.message, axis: .vertical)
                            .focused($focus, equals: .message)
                            .lineLimit(4...10)
                            .onChange(of: draft.message) { draft.message = String(draft.message.prefix(Self.messageLimit)) }
                    } header: {
                        Text("贈ることば")
                    } footer: {
                        if draft.message.count >= Self.messageLimit { Text("メッセージは\(Self.messageLimit)文字までです") }
                    }

                    Section {
                        DatePicker("開ける日", selection: $draft.openDate, in: Calendar.current.startOfDay(for: .now)..., displayedComponents: .date)
                            .environment(\.locale, Locale(identifier: "ja_JP"))
                    } footer: {
                        Text("この日まで、中身は見られません。")
                    }

                    Section {
                        MainPhotoRow(item: $pickerItem, photo: $photo, isLoading: isLoadingPhoto)
                        MemoryRow(items: $memoryItems, memories: $memories, isLoading: isLoadingMemories)
                    } header: {
                        Text("写真（任意）")
                    } footer: {
                        Text("思い出の写真は、開けたときに古い順に出てきます。")
                    }

                    Section("箱の色") { BoxColorPicker(color: $draft.color) }

                    Section {
                        LetterDesigner(title: trimmedTitle, message: draft.message, letter: $draft.letter) { isPreviewing = true }
                    } header: {
                        Text("開けたあとのカード")
                    } footer: {
                        Text("見本をタップするとプレビューできます。")
                    }

                    Section {
                        Button(action: save) { Text("この箱を保存").bold().frame(maxWidth: .infinity) }.disabled(!canSave)
                    } footer: {
                        Text(trimmedTitle.isEmpty ? "タイトルを入れると保存できます。" : recipient == nil ? "送る相手は、保存したあとに選べます。" : "次の画面で届けます。")
                    }
                }
                .onChange(of: focus) { _, field in
                    guard field != nil else { return }
                    // キーボードの陰に入らないよう、ことばの欄を上に寄せる
                    Task {
                        try? await Task.sleep(for: .milliseconds(350))
                        withAnimation { proxy.scrollTo(Field.title, anchor: .top) }
                    }
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle(recipient.map { "\($0.name)さんへの箱" } ?? "新しい箱")
            .navigationBarTitleDisplayMode(.inline)
            .warmForm()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル", systemImage: "xmark", role: .cancel) {
                        if hasDraft { isConfirmingDiscard = true } else { dismiss() }
                    }
                    .alert("書きかけの箱があります", isPresented: $isConfirmingDiscard) {
                        Button("書き続ける", role: .cancel) {}
                        Button("消す", role: .destructive) { dismiss() }
                    } message: {
                        Text("閉じると、入力した内容が消えます。")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存", systemImage: "checkmark", action: save)
                        .disabled(!canSave)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("入力を終える", systemImage: "keyboard.chevron.compact.down") { focus = nil }
                }
            }
        }
        .preferredColorScheme(.light)
        .interactiveDismissDisabled(hasDraft)
        .fullScreenCover(isPresented: $isPreviewing) {
            LetterPreview(box: draftBox, photo: photo.flatMap { UIImage(data: $0.full) }, memories: memories.map(\.image))
        }
        .task(id: pickerItem) { await loadPhoto() }
        .task(id: memoryItems) { await loadMemories() }
        .alert("うまくいきませんでした", isPresented: Binding(presenting: $errorMessage)) {} message: {
            Text(errorMessage ?? "")
        }
    }

    private var preview: some View {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: draft.openDate).day ?? 0
        return BoxCardView(title: trimmedTitle, color: draft.color, status: days > 0 ? .waiting(days: days) : .ready, label: "つくった箱")
            .frame(width: 250, height: 330)
            .scaleEffect(0.46)
            // キーボードが出ても、タイトルとメッセージの両方が見える高さに収める
            .frame(width: 115, height: 152)
            .animation(.default, value: draft.color)
            .animation(.default, value: draft.openDate)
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
            let processed = try await ImageProcessor.process(pickerItem.loadData())
            guard !Task.isCancelled else { return }
            photo = processed
        } catch {
            guard !Task.isCancelled else { return }
            self.pickerItem = nil
            photo = nil
            errorMessage = userMessage(for: error)
        }
    }

    private func loadMemories() async {
        guard !memoryItems.isEmpty else {
            isLoadingMemories = false
            memories = []
            return
        }
        isLoadingMemories = true
        defer { if !Task.isCancelled { isLoadingMemories = false } }
        do {
            var loaded: [Memory] = []
            for item in memoryItems {
                // 前に選んだ写真は読み直さない
                if let memory = memories.first(where: { $0.item == item }) {
                    loaded.append(memory)
                    continue
                }
                loaded.append(try Memory(item: item, processed: await ImageProcessor.processMemory(item.loadData())))
            }
            guard !Task.isCancelled else { return }
            memories = loaded.inFloatingOrder(by: \.takenAt)
        } catch {
            guard !Task.isCancelled else { return }
            // 読めた写真は残す
            memoryItems = memories.map(\.item)
            errorMessage = userMessage(for: error)
        }
    }

    private var draftBox: Box {
        Box(
            title: trimmedTitle, message: draft.message, openDate: Calendar.current.startOfDay(for: draft.openDate),
            color: draft.color, origin: .created, createdAt: .now, letter: draft.letter
        )
    }

    private func save() {
        do {
            let box = draftBox
            try store.add(box, photo: photo, memories: memories.map(\.jpeg))
            onSaved(box)
            dismiss()
        } catch {
            errorMessage = userMessage(for: error)
        }
    }
}
