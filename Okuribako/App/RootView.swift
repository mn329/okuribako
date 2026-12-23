import SwiftUI

struct RootView: View {
    private enum AppTab { case received, created, friends, settings }

    /// どれかが変わったら、待たずに取りに行く
    private struct CollectTrigger: Equatable {
        var phase: ScenePhase
        var token: String?
        var arrivals: Int
    }

    private enum SheetKind: Identifiable {
        case create(for: Friend?), receive, send(Box, to: Friend)

        var id: String {
            switch self {
            case .create: "create"
            case .receive: "receive"
            case .send: "send"
            }
        }
    }

    @Environment(BoxStore.self) private var store
    @Environment(FriendStore.self) private var friends
    @Environment(AccountStore.self) private var account
    @Environment(PushReceiver.self) private var push
    @Environment(\.scenePhase) private var scenePhase
    @State var isOnboarding: Bool
    var onOnboarded: () -> Void

    @State private var tab = AppTab.received
    @State private var sheet: SheetKind?
    /// 贈る相手を決めて作った箱。作る画面が閉じきってから、送る画面を出す
    @State private var gift: (box: Box, friend: Friend)?
    @State private var notice: String?
    @State private var newBoxID: Box.ID?
    /// リンクで届いた、相手のフレンドコード
    @State private var invitation: String?
    @State private var settingsPath: [SettingsPage] = []
    /// フレンドの画面から案内した。プロフィールを決めたら、そこへ戻す
    @State private var returnsToFriends = false

    var body: some View {
        TabView(selection: $tab) {
            Tab("とどいた", systemImage: "tray.and.arrow.down.fill", value: .received) {
                carousel(.received)
            }
            Tab("つくった", systemImage: "paperplane.fill", value: .created) {
                carousel(.created)
            }
            if friends.isAvailable {
                Tab("フレンド", systemImage: "person.2.fill", value: .friends) {
                    FriendsView(invitation: $invitation, onGift: { sheet = .create(for: $0) }, onSetUpProfile: setUpProfile)
                }
                .badge(friends.requests.count)
            }
            Tab("設定", systemImage: "gearshape.fill", value: .settings) {
                SettingsView(path: $settingsPath) {
                    if returnsToFriends { tab = .friends }
                }
            }
        }
        .tint(.brand)
        .accessibilityHidden(isOnboarding)
        // 届いたリンクを取りこぼさないように、一覧の上に重ねる
        .overlay {
            if isOnboarding {
                OnboardingView {
                    onOnboarded()
                    withAnimation { isOnboarding = false }
                }
                .tint(.brand)
                .transition(.opacity)
            }
        }
        .preferredColorScheme(.light)
        .sheet(item: $sheet, onDismiss: sendGift) { kind in
            switch kind {
            // 書いている途中に箱が届いても、結果が見えるようにする
            case .create(let friend):
                CreateBoxView(recipient: friend) { box in
                    tab = .created
                    gift = friend.map { (box, $0) }
                }
                .overlay(alignment: .top) { noticeView }
            case .receive: ReceiveView(onReceived: announce)
            case .send(let box, let friend): SendBoxView(box: box, recipient: friend)
            }
        }
        .onOpenURL(perform: open)
        .onChange(of: settingsPath) { _, path in if path.isEmpty { returnsToFriends = false } }
        .onChange(of: store.boxes.map(\.id)) { old, new in
            guard let added = new.last, !old.contains(added) else { return }
            newBoxID = added
            // 閉じているあいだに届いた箱は、通知から開いたときに目の前に出す
            if scenePhase != .active { tab = .received }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background && friends.profile != nil { GiftNotifier.schedule() }
        }
        // 届く見込みができてから、通知の許可を求める
        .task(id: friends.profile != nil && !isOnboarding) {
            if friends.profile != nil, !isOnboarding, asksForNotifications {
                await GiftNotifier.askPermission()
                push.start()
            }
        }
        .onChange(of: friends.profile == nil) { _, hasLeft in
            if hasLeft { Task { await push.stop() } }
        }
        // 閉じているときに押された分も、ここで拾う
        .onChange(of: push.opened, initial: true) { _, kind in
            guard let kind else { return }
            push.opened = nil
            tab = kind == .request && friends.isAvailable ? .friends : .received
        }
        .task(id: CollectTrigger(phase: scenePhase, token: push.token, arrivals: push.arrivals)) {
            // 通知を許可していない人にも届くように、開いているあいだは自分でも取りに行く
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
        BoxCarouselView(origin: origin, newBoxID: newBoxID, onCreate: { sheet = .create(for: nil) }, onReceive: { sheet = .receive })
    }

    private func setUpProfile() {
        returnsToFriends = true
        settingsPath = [.profile]
        tab = .settings
    }

    private func sendGift() {
        guard let gift else { return }
        self.gift = nil
        sheet = .send(gift.box, to: gift.friend)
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
        if SignInFlow.handle(url) { return }
        if let id = BoxLink.id(from: url) {
            // ウィジェットから。もう消した箱なら、一覧を開くだけ
            guard let box = store.boxes.first(where: { $0.id == id }) else { return }
            tab = box.origin == .created ? .created : .received
            newBoxID = nil
            Task { newBoxID = id }
            return
        }
        if let code = ShareCode.friendCode(from: url), friends.isAvailable {
            invitation = code
            // 書きかけの箱は閉じない。閉じたあとにフレンドの画面が見える
            if case .receive = sheet { sheet = nil }
            tab = .friends
            return
        }
        // 書きかけの箱は閉じない
        if case .receive = sheet { sheet = nil }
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
        #if DEBUG
        if OkuribakoApp.checksOnlyInBackground { return true }
        #endif
        // 読めなかった内容があれば、サーバーから戻す前に読み直す
        do {
            try store.loadIfNeeded()
            try friends.loadIfNeeded()
            try await account.restoreIfNeeded()
        } catch { return false }
        if let token = push.token {
            do { try await friends.registerDevice(token) } catch { PushReceiver.logger.error("通知の宛先を保存できません: \(error, privacy: .public)") }
        }
        guard let senders = try? await friends.collect(into: store) else { return false }
        if let first = senders.first {
            let names = Set(senders).count > 1 ? "\(first)さんたち" : "\(first)さん"
            show("\(names)からプレゼントが届きました")
        }
        return true
    }

    /// UI テストでは、頼まれたときだけ確認を出す
    private var asksForNotifications: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.environment["OKURIBAKO_TEST_STORE"] != nil { return OkuribakoApp.checksOnlyInBackground }
        #endif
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
