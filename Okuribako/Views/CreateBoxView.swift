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

                    Section("テンプレート") { templatePicker }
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
                        Text("この日が来るまで、中身は見られません。")
                    }

                    Section {
                        photoRow
                        memoryRow
                    } header: {
                        Text("写真（なくても作れます）")
                    } footer: {
                        Text("思い出の写真は、箱を開けたときに古い順に浮かびます。")
                    }

                    Section("箱の色") { colorPicker }

                    Section {
                        letterSample
                        paperPicker
                        Picker("書体", selection: $draft.letter.font) {
                            ForEach(LetterFont.allCases, id: \.self) { Text($0.name) }
                        }
                        .pickerStyle(.segmented)
                        effectPicker
                    } header: {
                        Text("開けたあとのカード")
                    } footer: {
                        Text("見本をタップすると、開けたあとの画面を確かめられます。")
                    }

                    Section {
                        Button(action: save) { Text("この箱を保存").bold().frame(maxWidth: .infinity) }.disabled(!canSave)
                    } footer: {
                        Text(trimmedTitle.isEmpty ? "タイトルを入れると保存できます。" : recipient == nil ? "保存したあとに、送る相手を選べます。" : "保存すると、届ける画面に進みます。")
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
                    .confirmationDialog("書きかけの箱があります", isPresented: $isConfirmingDiscard, titleVisibility: .visible) {
                        Button("入力した内容を破棄", role: .destructive) { dismiss() }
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

    private var templatePicker: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(BoxTemplate.all) { option in
                    Button {
                        withAnimation {
                            draft = option.apply(to: draft, replacing: template, now: .now, calendar: .current)
                            template = option
                        }
                    } label: {
                        chip(option.name, symbol: option.symbol, isSelected: option == template)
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

    private func chip(_ name: String, symbol: String, isSelected: Bool) -> some View {
        Label(name, systemImage: symbol)
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .foregroundStyle(isSelected ? .white : .primary)
            .background(isSelected ? Color.brand : .white, in: .capsule)
            .overlay { Capsule().strokeBorder(.primary.opacity(isSelected ? 0 : 0.12)) }
    }

    // MARK: - 開けたあとのカード

    private var letterSample: some View {
        Button { isPreviewing = true } label: {
            VStack(alignment: .leading, spacing: 8) {
                Text(trimmedTitle.isEmpty ? "タイトル" : trimmedTitle).font(draft.letter.font.title).lineLimit(1)
                Text(draft.message.isEmpty ? "ここにメッセージが入ります。" : draft.message)
                    .font(draft.letter.font.body)
                    .lineLimit(2, reservesSpace: true)
            }
            .multilineTextAlignment(.leading)
            .foregroundStyle(draft.letter.paper.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .background(draft.letter.paper.color)
            .overlay { EffectView(effect: draft.letter.effect, isOnLight: !draft.letter.paper.isDark, head: 5).id(draft.letter.effect) }
            .clipShape(.rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("開けたあとのカードを見る")
        .accessibilityIdentifier("letter-sample")
    }

    private var paperPicker: some View {
        HStack {
            ForEach(LetterPaper.allCases, id: \.self) { option in
                let isSelected = option == draft.letter.paper
                Button { draft.letter.paper = option } label: {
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
                    let isSelected = option == draft.letter.effect
                    Button { draft.letter.effect = option } label: {
                        chip(option.name, symbol: option.symbol, isSelected: isSelected)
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

    @ViewBuilder
    private var photoRow: some View {
        let isLoading = isLoadingPhoto, hasPhoto = photo != nil
        PhotosPicker(selection: $pickerItem, matching: .images) {
            HStack {
                Text("メインの写真").foregroundStyle(Color.primary)
                Spacer()
                if isLoading {
                    ProgressView()
                } else {
                    Text(hasPhoto ? "変更" : "選択")
                }
            }
        }
        .accessibilityIdentifier("photo-picker")
        if let photo, let image = UIImage(data: photo.thumb) {
            HStack {
                PhotoTile(image: image, name: "メインの写真") {
                    pickerItem = nil
                    self.photo = nil
                }
                .frame(width: 140)
                Spacer()
            }
        }
    }

    @ViewBuilder
    private var memoryRow: some View {
        let isLoading = isLoadingMemories, count = memories.count
        PhotosPicker(selection: $memoryItems, maxSelectionCount: BoxContent.maxMemories, selectionBehavior: .ordered, matching: .images) {
            HStack {
                Text("思い出の写真").foregroundStyle(Color.primary)
                Spacer()
                if isLoading {
                    ProgressView()
                } else {
                    Text(count == 0 ? "\(BoxContent.maxMemories)枚まで" : "\(count) / \(BoxContent.maxMemories)枚")
                }
            }
        }
        .accessibilityIdentifier("memory-picker")
        if !memories.isEmpty {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                ForEach(Array(memories.enumerated()), id: \.element.id) { index, memory in
                    PhotoTile(image: memory.image, name: "思い出の写真 \(index + 1)") {
                        withAnimation {
                            memories.removeAll { $0.id == memory.id }
                            // 次に選ぶときの、選択済みの印も外す
                            memoryItems.removeAll { $0 == memory.item }
                        }
                    }
                }
            }
            .padding(.vertical, 6)
        }
    }

    private var colorPicker: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 12) {
            ForEach(BoxColor.allCases, id: \.self) { option in
                Button {
                    draft.color = option
                } label: {
                    Circle()
                        .fill(LinearGradient(colors: [option.meshColors[0], option.base], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 34, height: 34)
                        .padding(4)
                        .overlay { Circle().strokeBorder(Color.brand, lineWidth: option == draft.color ? 2.5 : 0) }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.name)
                .accessibilityAddTraits(option == draft.color ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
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
                guard let data = try await item.loadTransferable(type: Data.self) else { throw ImageProcessorError.unreadable }
                loaded.append(try Memory(item: item, processed: await ImageProcessor.processMemory(data)))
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

/// 選んだ思い出の写真。入力のたびに画像を読み直さないよう、一緒に持つ
private struct Memory: Identifiable {
    let id = UUID()
    let item: PhotosPickerItem
    let jpeg: Data
    let takenAt: Date?
    let image: UIImage

    init(item: PhotosPickerItem, processed: ProcessedMemory) throws {
        guard let image = UIImage(data: processed.jpeg) else { throw ImageProcessorError.unreadable }
        self.item = item
        jpeg = processed.jpeg
        takenAt = processed.takenAt
        self.image = image
    }
}

/// 選んだ写真。右上の × で外す
private struct PhotoTile: View {
    let image: UIImage
    let name: String
    let onRemove: () -> Void

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay { Image(uiImage: image).resizable().scaledToFill() }
            .clipShape(.rect(cornerRadius: 12))
            .accessibilityElement()
            .accessibilityLabel(name)
            .accessibilityAddTraits(.isImage)
            .overlay(alignment: .topTrailing) {
                Button(action: onRemove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 26)
                        .background(.black.opacity(0.65), in: .circle)
                        .overlay { Circle().strokeBorder(.white.opacity(0.8), lineWidth: 1) }
                        // 見た目より広い範囲で押せるようにする
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .offset(x: 5, y: -5)
                .accessibilityLabel("\(name)を外す")
            }
    }
}
