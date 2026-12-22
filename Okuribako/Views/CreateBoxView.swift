import PhotosUI
import SwiftUI

struct CreateBoxView: View {
    var onSaved: () -> Void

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

    private var trimmedTitle: String { draft.title.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// ひな形を選んだだけで、まだ何も書いていなければ false
    private var hasDraft: Bool {
        (!draft.title.isEmpty && draft.title != template?.title)
            || (!draft.message.isEmpty && draft.message != template?.message)
            || photo != nil || !memories.isEmpty
    }

    var body: some View {
        NavigationStack {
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
                        .onChange(of: draft.title) { draft.title = String(draft.title.prefix(Self.titleLimit)) }
                    TextField("メッセージ", text: $draft.message, axis: .vertical)
                        .lineLimit(4...10)
                        .onChange(of: draft.message) { draft.message = String(draft.message.prefix(Self.messageLimit)) }
                } footer: {
                    if draft.message.count >= Self.messageLimit { Text("メッセージは\(Self.messageLimit)文字までです") }
                }

                Section {
                    photoRow
                    memoryRow
                } footer: {
                    Text("思い出の写真は、箱を開けたときに古い順に浮かびます。")
                }

                Section {
                    DatePicker("開ける日", selection: $draft.openDate, in: Calendar.current.startOfDay(for: .now)..., displayedComponents: .date)
                        .environment(\.locale, Locale(identifier: "ja_JP"))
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
                        .disabled(trimmedTitle.isEmpty || isLoadingPhoto || isLoadingMemories)
                }
            }
        }
        .preferredColorScheme(.dark)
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
            .scaleEffect(0.72)
            .frame(width: 180, height: 238)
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
            .foregroundStyle(isSelected ? .black : .white)
            .background(isSelected ? .white : Color(hex: 0x3A3A3C), in: .capsule)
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
                            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.white, lineWidth: isSelected ? 2.5 : 0) }
                        Text(option.name).font(.caption2).foregroundStyle(isSelected ? .white : .gray)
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
        PhotosPicker(selection: $pickerItem, matching: .images) {
            HStack {
                Text("メインの写真").foregroundStyle(.white)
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

    @ViewBuilder
    private var memoryRow: some View {
        PhotosPicker(selection: $memoryItems, maxSelectionCount: BoxContent.maxMemories, selectionBehavior: .ordered, matching: .images) {
            HStack {
                Text("思い出の写真").foregroundStyle(.white)
                Spacer()
                if isLoadingMemories {
                    ProgressView()
                } else {
                    Text(memories.isEmpty ? "\(BoxContent.maxMemories)枚まで" : "\(memories.count)枚")
                }
            }
        }
        .accessibilityIdentifier("memory-picker")
        if !memories.isEmpty {
            HStack(spacing: 8) {
                ForEach(memories) { memory in
                    Image(uiImage: memory.image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 44, height: 44)
                        .clipShape(.rect(cornerRadius: 8))
                }
            }
            .accessibilityElement()
            .accessibilityLabel("思い出の写真 \(memories.count)枚")
            Button("思い出を外す", role: .destructive) {
                memoryItems = []
                memories = []
            }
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
                        .overlay { Circle().strokeBorder(.white, lineWidth: option == draft.color ? 2.5 : 0) }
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
            var loaded: [ProcessedMemory] = []
            for item in memoryItems {
                guard let data = try await item.loadTransferable(type: Data.self) else { throw ImageProcessorError.unreadable }
                loaded.append(try await ImageProcessor.processMemory(data))
            }
            guard !Task.isCancelled else { return }
            memories = loaded.inFloatingOrder.compactMap(Memory.init)
        } catch {
            guard !Task.isCancelled else { return }
            memoryItems = []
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
            try store.add(draftBox, photo: photo, memories: memories.map(\.jpeg))
            dismiss()
            onSaved()
        } catch {
            errorMessage = userMessage(for: error)
        }
    }
}

/// 選んだ思い出の写真。入力のたびに画像を読み直さないよう、一緒に持つ
private struct Memory: Identifiable {
    let id = UUID()
    let jpeg: Data
    let image: UIImage

    init?(_ memory: ProcessedMemory) {
        guard let image = UIImage(data: memory.jpeg) else { return nil }
        jpeg = memory.jpeg
        self.image = image
    }
}
