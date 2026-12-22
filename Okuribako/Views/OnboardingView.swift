import SwiftUI

/// 初めて開いたとき。チュートリアルのあとに、名前とログインを決める（どちらも飛ばせる）
struct OnboardingView: View {
    var onFinish: () -> Void

    @Environment(AccountStore.self) private var account
    @State private var isSettingUp = false

    var body: some View {
        Group {
            if isSettingUp {
                ProfileSetupView(onFinish: onFinish)
            } else {
                // サーバーを使えないときは、決めることが無い
                TutorialView { if account.isAvailable { withAnimation { isSettingUp = true } } else { onFinish() } }
            }
        }
        .transition(.opacity)
    }
}

/// 作る → 待つ → 開ける、を順に見せる。最後は実際に箱を開けてもらう
struct TutorialView: View {
    private enum Page: Int, CaseIterable { case create, wait, open }

    var onFinish: () -> Void

    @State private var page = Page.create
    @State private var sequence = OpeningSequence()

    private var isOpened: Bool { sequence.phase >= .rise }

    var body: some View {
        VStack(spacing: 0) {
            Button("スキップ", action: onFinish)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, 24)
                .padding(.top, 12)
            Spacer(minLength: 0)
            picture
            Spacer(minLength: 0)
            VStack(spacing: 10) {
                Text(title)
                    .font(.system(.title, design: .serif, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Text(message).font(.subheadline).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .contentTransition(.opacity)
            .padding(.horizontal, 32)
            .frame(minHeight: 120, alignment: .top)
            dots.padding(.vertical, 18)
            Button(action: next) { Text(page == .open ? "はじめる" : "つぎへ").frame(maxWidth: .infinity) }
                .buttonStyle(.glassProminent)
                .foregroundStyle(.black)
                .tint(.white)
                .controlSize(.large)
                .padding(.horizontal, 32)
                .padding(.bottom, 20)
                // 開けてみるまでは「スキップ」だけにして、箱に目を向ける
                .opacity(page == .open && !isOpened ? 0 : 1)
                .disabled(page == .open && !isOpened)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Color.night.ignoresSafeArea() }
        .overlay { if page == .open && sequence.phase >= .hinge { EffectView(effect: .confetti, isOnLight: false).ignoresSafeArea() } }
        .animation(.easeInOut(duration: 0.35), value: page)
        .animation(.easeInOut(duration: 0.35), value: isOpened)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var picture: some View {
        switch page {
        case .create: card(status: .ready, title: "お誕生日おめでとう")
        case .wait: card(status: .waiting(days: 3), title: "お誕生日おめでとう")
        case .open: GiftStage(color: .red, sequence: sequence)
        }
    }

    private func card(status: BoxCardView.Status, title: String) -> some View {
        BoxCardView(title: title, color: .red, status: status, label: page == .create ? "つくった箱" : "とどいた箱", isAnimated: false)
            .frame(width: 250, height: 370)
            .accessibilityHidden(true)
            .transition(.opacity)
    }

    private var title: String {
        switch page {
        case .create: "箱を作る"
        case .wait: "その日まで待つ"
        case .open: isOpened ? "開きました！" : "長押しで開ける"
        }
    }

    private var message: String {
        switch page {
        case .create: "メッセージと写真を入れて、開ける日を決めます。\nできた箱は、フレンドやコードで届けられます。"
        case .wait: "開ける日が来るまで、中身は見られません。\n楽しみに待ちましょう。"
        case .open: isOpened ? "大切な日に、手紙と思い出が届きます。" : "箱を長押ししてみてください。"
        }
    }

    private var dots: some View {
        HStack(spacing: 7) {
            ForEach(Page.allCases, id: \.self) { Circle().fill(.white.opacity($0 == page ? 1 : 0.3)).frame(width: 7, height: 7) }
        }
        .accessibilityHidden(true)
    }

    private func next() {
        if let next = Page(rawValue: page.rawValue + 1) { page = next } else { onFinish() }
    }
}

private struct ProfileSetupView: View {
    var onFinish: () -> Void

    @Environment(FriendStore.self) private var friends
    @Environment(AccountStore.self) private var account
    @State private var runner = ActionRunner()

    var body: some View {
        NavigationStack {
            Form {
                NameSection(runner: runner)
                AccountSection(runner: runner)
                if account.isSignedIn && friends.profile != nil { UserIDSection(runner: runner) }
            }
            .navigationTitle("ユーザー設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(friends.profile == nil ? "あとで" : "完了", action: onFinish).disabled(runner.isWorking)
                }
            }
            .errorAlert(runner)
        }
        .preferredColorScheme(.dark)
    }
}
