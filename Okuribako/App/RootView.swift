import SwiftUI

struct RootView: View {
    private enum SheetKind: String, Identifiable {
        case create, receive
        var id: Self { self }
    }

    @Environment(BoxStore.self) private var store
    @State private var tab = BoxOrigin.received
    @State private var sheet: SheetKind?
    @State private var notice: String?
    @State private var newBoxID: Box.ID?

    var body: some View {
        TabView(selection: $tab) {
            Tab("とどいた", systemImage: "tray.and.arrow.down.fill", value: .received) {
                carousel(.received)
            }
            Tab("つくった", systemImage: "paperplane.fill", value: .created) {
                carousel(.created)
            }
        }
        .tint(.white)
        .preferredColorScheme(.dark)
        .sheet(item: $sheet) { kind in
            switch kind {
            // 書いている途中に箱が届いても、結果が見えるようにする
            case .create: CreateBoxView { tab = .created }.overlay(alignment: .top) { noticeView }
            case .receive: ReceiveView(onReceived: announce)
            }
        }
        .onOpenURL(perform: open)
        .onChange(of: store.boxes.map(\.id)) { old, new in
            if let added = new.last, !old.contains(added) { newBoxID = added }
        }
        .overlay(alignment: .top) { noticeView }
        .task(id: notice) {
            guard notice != nil else { return }
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            withAnimation { notice = nil }
        }
    }

    private func carousel(_ origin: BoxOrigin) -> some View {
        BoxCarouselView(origin: origin, newBoxID: newBoxID, onCreate: { sheet = .create }, onReceive: { sheet = .receive })
    }

    @ViewBuilder
    private var noticeView: some View {
        if let notice {
            Text(notice)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .glassEffect()
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
                .accessibilityIdentifier("notice")
        }
    }

    /// 届いたファイルか、`okuribako://receive/…` のリンク
    private func open(_ url: URL) {
        if let id = BoxLink.id(from: url) {
            // ウィジェットから。もう消した箱なら、一覧を開くだけ
            guard let box = store.boxes.first(where: { $0.id == id }) else { return }
            tab = box.origin
            newBoxID = nil
            Task { newBoxID = id }
            return
        }
        // 書きかけの箱は閉じない
        if sheet == .receive { sheet = nil }
        Task {
            do {
                if url.isFileURL {
                    announce(try await store.importFile(at: url))
                } else if let code = ShareCode.code(from: url) {
                    announce(try await store.receive(code: code))
                } else {
                    throw DeliveryError.notFound
                }
            } catch {
                show(userMessage(for: error))
            }
        }
    }

    private func announce(_ result: BoxStore.ImportResult) {
        tab = .received
        switch result {
        case .added: show("箱がとどきました")
        case .duplicate: show("この箱はもう受け取っています")
        }
    }

    private func show(_ message: String) {
        withAnimation { notice = message }
        AccessibilityNotification.Announcement(message).post()
    }
}
