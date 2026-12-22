import GoogleSignIn
import SwiftUI

struct RootView: View {
    private enum SheetKind: String, Identifiable {
        case create, receive, friends, settings
        var id: Self { self }
    }

    @Environment(BoxStore.self) private var store
    @Environment(FriendStore.self) private var friends
    @Environment(AccountStore.self) private var account
    @Environment(\.scenePhase) private var scenePhase
    @State var isOnboarding: Bool
    var onOnboarded: () -> Void

    @State private var tab = BoxOrigin.received
    @State private var sheet: SheetKind?
    @State private var notice: String?
    @State private var newBoxID: Box.ID?
    /// リンクで届いた、相手のフレンドコード
    @State private var invitation: String?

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
        .accessibilityHidden(isOnboarding)
        // 届いたリンクを取りこぼさないように、一覧の上に重ねる
        .overlay {
            if isOnboarding {
                OnboardingView {
                    onOnboarded()
                    withAnimation { isOnboarding = false }
                }
                .tint(.white)
                .transition(.opacity)
            }
        }
        .preferredColorScheme(.dark)
        .sheet(item: $sheet) { kind in
            switch kind {
            // 書いている途中に箱が届いても、結果が見えるようにする
            case .create: CreateBoxView { tab = .created }.overlay(alignment: .top) { noticeView }
            case .receive: ReceiveView(onReceived: announce)
            case .friends: FriendsView(invitation: invitation).onDisappear { invitation = nil }.overlay(alignment: .top) { noticeView }
            case .settings: SettingsView().overlay(alignment: .top) { noticeView }
            }
        }
        .onOpenURL(perform: open)
        .onChange(of: store.boxes.map(\.id)) { old, new in
            if let added = new.last, !old.contains(added) { newBoxID = added }
        }
        // 書きかけの箱を閉じてから、フレンドの画面を出す
        .onChange(of: sheet) { old, new in
            if old == .create, new == nil, invitation != nil { sheet = .friends }
        }
        .task(id: scenePhase) {
            // 通知は送れないので、開いているあいだに取りに行く
            while scenePhase == .active && !Task.isCancelled {
                let isDone = await collect()
                try? await Task.sleep(for: .seconds(isDone ? 60 : 10))
            }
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
        BoxCarouselView(origin: origin, newBoxID: newBoxID, onCreate: { sheet = .create }, onReceive: { sheet = .receive }, onFriends: { sheet = .friends }, onSettings: { sheet = .settings })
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
        // Google のログイン画面から戻ってきた
        if GIDSignIn.sharedInstance.handle(url) { return }
        if let id = BoxLink.id(from: url) {
            // ウィジェットから。もう消した箱なら、一覧を開くだけ
            guard let box = store.boxes.first(where: { $0.id == id }) else { return }
            tab = box.origin
            newBoxID = nil
            Task { newBoxID = id }
            return
        }
        if let code = ShareCode.friendCode(from: url), friends.isAvailable {
            invitation = code
            if sheet != .create { sheet = .friends }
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

    /// フレンドから届いた箱を取り込む。通信できなければ false
    private func collect() async -> Bool {
        do { try await account.restoreIfNeeded() } catch { return false }
        guard let senders = try? await friends.collect(into: store) else { return false }
        if let first = senders.first {
            let names = Set(senders).count > 1 ? "\(first)さんたち" : "\(first)さん"
            show("\(names)から箱がとどきました")
        }
        return true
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
