import PhotosUI
import SwiftUI

/// 読み込みは、行が画面の外に出ても止まらないように `CreateBoxView` が行う
struct MainPhotoRow: View {
    @Binding var item: PhotosPickerItem?
    @Binding var photo: ProcessedPhoto?
    let isLoading: Bool

    @ViewBuilder
    var body: some View {
        let isLoading = isLoading, hasPhoto = photo != nil
        PhotosPicker(selection: $item, matching: .images) {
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
                    item = nil
                    self.photo = nil
                }
                .frame(width: 140)
                Spacer()
            }
        }
    }
}

struct MemoryRow: View {
    @Binding var items: [PhotosPickerItem]
    @Binding var memories: [Memory]
    let isLoading: Bool

    @ViewBuilder
    var body: some View {
        let isLoading = isLoading, count = memories.count
        PhotosPicker(selection: $items, maxSelectionCount: BoxContent.maxMemories, selectionBehavior: .ordered, matching: .images) {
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
                            items.removeAll { $0 == memory.item }
                        }
                    }
                }
            }
            .padding(.vertical, 6)
        }
    }
}

/// 選んだ思い出の写真。入力のたびに画像を読み直さないよう、一緒に持つ
struct Memory: Identifiable {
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

extension PhotosPickerItem {
    func loadData() async throws -> Data {
        guard let data = try await loadTransferable(type: Data.self) else { throw ImageProcessorError.unreadable }
        return data
    }
}
