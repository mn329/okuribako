import XCTest

/// 初めて開いたときの画面と、アカウント・検索・承認の通し
@MainActor
final class AccountFlowTests: XCTestCase {
    private var app: XCUIApplication!
    private var environment: [String: String] { ProcessInfo.processInfo.environment }

    override func setUp() async throws { continueAfterFailure = false }

    private func launch(store: String, account: String? = nil, isOnboarding: Bool = false, qr: String? = nil) {
        app?.terminate()
        app = XCUIApplication()
        app.launchEnvironment["OKURIBAKO_TEST_STORE"] = store
        if isOnboarding { app.launchEnvironment["OKURIBAKO_ONBOARDING"] = "1" }
        app.launchEnvironment["OKURIBAKO_TEST_QR"] = qr
        app.launchEnvironment["OKURIBAKO_TEST_ACCOUNT"] = account ?? "nobody"
        app.launchArguments = ["-useFirebaseEmulator"]
        app.launch()
    }

    private func tap(_ label: String, timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons[label].firstMatch
        // 画面の外にある行は、送るまで作られない
        _ = button.waitForExistence(timeout: timeout)
        for _ in 0..<4 where !(button.exists && button.isHittable) { app.swipeUp() }
        XCTAssertTrue(button.exists, label, file: file, line: line)
        button.tap()
    }

    private func type(_ text: String, into label: String) {
        let field = app.textFields[label].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), label)
        for _ in 0..<4 where !field.isHittable { app.swipeUp() }
        field.tap()
        field.typeText(text + "\n")
    }

    func testTutorialOpensABoxOnlyOnTheFirstLaunch() {
        let store = "uitest-\(UUID().uuidString)"
        launch(store: store, isOnboarding: true)
        XCTAssertTrue(app.staticTexts["箱を作る"].waitForExistence(timeout: 10))
        shoot("tutorial-1")
        tap("つぎへ")
        XCTAssertTrue(app.staticTexts["その日まで待つ"].waitForExistence(timeout: 5))
        sleep(1)
        shoot("tutorial-2")
        tap("つぎへ")
        XCTAssertTrue(app.staticTexts["長押しで開ける"].waitForExistence(timeout: 5))
        sleep(1)
        shoot("tutorial-3")
        app.descendants(matching: .any)["gift-box"].press(forDuration: 1.5)
        XCTAssertTrue(app.staticTexts["開きました！"].waitForExistence(timeout: 10))
        shoot("tutorial-4")
        tap("はじめる")
        XCTAssertTrue(app.staticTexts["アカウントを作る"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Appleで続ける"].exists && app.buttons["Googleで続ける"].exists)
        sleep(1)
        shoot("setup")
        // 途中で閉じても、次に開いたときにまた出る
        launch(store: store)
        tap("スキップ")
        tap("あとで登録する")
        XCTAssertTrue(app.descendants(matching: .any)["box-サンプルの箱"].waitForExistence(timeout: 5))
        launch(store: store)
        XCTAssertTrue(app.descendants(matching: .any)["box-サンプルの箱"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["スキップ"].exists)
        // 設定から見直せる
        tap("設定")
        tap("使い方を見る")
        tap("スキップ")
        XCTAssertTrue(app.navigationBars["設定"].waitForExistence(timeout: 5))
    }

    /// ログインしなくても箱は作って送れる。フレンドだけは、ログインを求める
    func testOnlyFriendsNeedAnAccount() {
        launch(store: "uitest-\(UUID().uuidString)")
        tap("フレンド")
        XCTAssertTrue(app.staticTexts["プロフィールを設定してください"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Googleで続ける"].exists)
        XCTAssertFalse(app.buttons["フレンドを追加"].exists)
        sleep(1)
        shoot("friends-signed-out")
        // 案内から、設定の中のプロフィール設定に進む
        tap("プロフィール設定へ")
        XCTAssertTrue(app.navigationBars["プロフィール設定"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Appleで続ける"].exists && app.buttons["Googleで続ける"].exists)
        sleep(1)
        shoot("profile-signed-out")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["ログインして名前とIDを決める"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["ログアウト"].exists)
        sleep(1)
        shoot("settings-signed-out")
        for page in ["利用規約", "プライバシーポリシー", "お問い合わせ"] {
            XCTAssertTrue(app.descendants(matching: .any)[page].firstMatch.exists, page)
        }

        app.tabBars.buttons["つくった"].tap()
        app.buttons.matching(NSPredicate(format: "label == '箱を作る'")).firstMatch.tap()
        tap("クリスマス")
        app.buttons["保存"].tap()
        XCTAssertTrue(app.buttons["送る"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["送る"].firstMatch.tap()
        XCTAssertTrue(app.buttons["コードで送る"].waitForExistence(timeout: 5))
        tap("フレンドを追加")
        XCTAssertTrue(app.staticTexts["プロフィールを設定してください"].waitForExistence(timeout: 5))
        sleep(1)
        shoot("add-friend-signed-out")
    }

    /// エミュレータが要る。送る画面から進んでも、ログイン → プロフィール → 相手を探す、の順に進んで、送る画面に戻れる
    func testAddingAFriendFromTheSendScreen() throws {
        guard environment["EMULATOR"] != nil else { throw XCTSkip("エミュレータを使うときだけ実行する") }
        launch(store: "uitest-\(UUID().uuidString)", account: "s\(Int.random(in: 10_000...99_999))")
        tap("つくった")
        app.buttons.matching(NSPredicate(format: "label == '箱を作る'")).firstMatch.tap()
        tap("クリスマス")
        app.buttons["保存"].tap()
        XCTAssertTrue(app.buttons["送る"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["送る"].firstMatch.tap()
        XCTAssertTrue(app.buttons["コードで送る"].waitForExistence(timeout: 5))
        tap("フレンドを追加")
        tap("プロフィール設定へ")
        tap("Googleで続ける")
        XCTAssertTrue(app.textFields["名前（ニックネーム）"].waitForExistence(timeout: 20))
        sleep(1)
        shoot("add-friend-profile")
        XCTAssertLessThan(app.navigationBars["プロフィール設定"].frame.minY, app.frame.height / 4, "入力欄が見えるように、全体に広がる")
        type("Sora", into: "名前（ニックネーム）")
        tap("保存する")
        XCTAssertTrue(app.textFields["探すユーザーID"].waitForExistence(timeout: 20), "そのまま探せる")
        XCTAssertTrue(app.navigationBars["フレンドを追加"].exists)
        sleep(1)
        shoot("add-friend")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["コードで送る"].waitForExistence(timeout: 5))
    }

    /// エミュレータが要る。1 台で、2 人が順に使う
    func testFindsSomeoneByPartOfTheirIDAndBecomesFriends() throws {
        guard environment["EMULATOR"] != nil else { throw XCTSkip("エミュレータを使うときだけ実行する") }
        let tag = String(Int.random(in: 10_000...99_999)), minami = "uitest-m\(tag)", aoi = "uitest-a\(tag)"

        // 初めて開いて、アカウントとプロフィールを作るところから
        launch(store: minami, account: "m\(tag)", isOnboarding: true)
        tap("スキップ")
        tap("Googleで続ける")
        type("Minami", into: "名前（ニックネーム）")
        type("旅とコーヒーが好きです", into: "ひとこと")
        type("mi.nami\(tag)", into: "ユーザーID")
        sleep(1)
        shoot("profile")
        tap("始める")
        XCTAssertTrue(app.descendants(matching: .any)["box-サンプルの箱"].waitForExistence(timeout: 20))
        tap("設定")
        XCTAssertTrue(app.staticTexts["Googleでログイン中"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["@mi.nami\(tag)"].exists)
        shoot("settings")
        // 確認は中央に出て、やめられる
        tap("ログアウト")
        XCTAssertTrue(app.alerts["ログアウトしますか？"].waitForExistence(timeout: 5))
        sleep(1)
        shoot("sign-out")
        app.alerts.buttons["キャンセル"].tap()
        tap("アカウントを削除")
        XCTAssertTrue(app.alerts["アカウントを削除しますか？"].waitForExistence(timeout: 5))
        sleep(1)
        shoot("delete-account")
        app.alerts.buttons["キャンセル"].tap()
        XCTAssertTrue(app.staticTexts["Googleでログイン中"].exists)

        // 編集して、右上から保存する
        app.staticTexts["@mi.nami\(tag)"].firstMatch.tap()
        let save = app.navigationBars["プロフィール設定"].buttons["保存する"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertFalse(save.isEnabled, "変えるまでは押せない")
        type("と旅", into: "ひとこと")
        sleep(1)
        shoot("profile-edit")
        save.tap()
        XCTAssertTrue(app.navigationBars["設定"].waitForExistence(timeout: 20), "保存したら戻る")

        launch(store: aoi, account: "a\(tag)")
        tap("フレンド")
        tap("プロフィール設定へ")
        tap("Googleで続ける")
        type("aoi\(tag)", into: "ユーザーID")
        type("Sora", into: "名前（ニックネーム）")
        tap("保存する")
        XCTAssertTrue(app.navigationBars["フレンド"].waitForExistence(timeout: 20))
        tap("フレンドを追加")
        type("i.nami\(tag)", into: "探すユーザーID")
        tap("Minamiさんに申請", timeout: 20)
        XCTAssertTrue(app.staticTexts["申請中"].waitForExistence(timeout: 20))
        shoot("search")
        tap("Minamiさんのメニュー")
        XCTAssertTrue(app.buttons["ブロックする"].waitForExistence(timeout: 5))
        tap("通報する")
        XCTAssertTrue(app.alerts["通報しますか？"].waitForExistence(timeout: 5))
        sleep(1)
        shoot("report")
        app.alerts.buttons["キャンセル"].tap()
        // ブロックすると、確かめないと申請できない
        tap("Minamiさんのメニュー")
        tap("ブロックする")
        XCTAssertTrue(app.alerts.buttons["ブロックする"].waitForExistence(timeout: 5))
        app.alerts.buttons["ブロックする"].tap()
        tap("Minamiさんのブロックを解除", timeout: 20)
        XCTAssertTrue(app.alerts.buttons["解除して申請"].waitForExistence(timeout: 5))
        sleep(1)
        shoot("unblock")
        app.alerts.buttons["解除して申請"].tap()
        XCTAssertTrue(app.staticTexts["申請中"].waitForExistence(timeout: 20))
        tap("自分のQRコードを見せる")
        XCTAssertTrue(app.images["フレンドになるための QR コード"].waitForExistence(timeout: 5))
        sleep(1)
        shoot("my-code")

        // 起動し直すとログインが消えるので、もう使われているアカウントとして入り直す
        launch(store: minami, account: "m\(tag)")
        tap("設定")
        app.staticTexts["ログインして名前とIDを決める"].firstMatch.tap()
        tap("Googleで続ける")
        tap("切り替える", timeout: 20)
        XCTAssertTrue(app.staticTexts["Googleでログイン中"].waitForExistence(timeout: 30))
        tap("フレンド")
        XCTAssertTrue(app.buttons["Soraさんを承認"].waitForExistence(timeout: 20))
        shoot("request")
        tap("Soraさんを承認")
        let friend = app.descendants(matching: .any)["friend-Sora"].firstMatch
        XCTAssertTrue(friend.waitForExistence(timeout: 20))
        shoot("friends")

        // 相手のページから、箱を作って贈る
        friend.tap()
        XCTAssertTrue(app.buttons["箱を作って贈る"].waitForExistence(timeout: 5))
        sleep(1)
        shoot("friend-detail")
        XCTAssertTrue(app.buttons["Soraさんのメニュー"].exists)
        tap("箱を作って贈る")
        XCTAssertTrue(app.navigationBars["Soraさんへの箱"].waitForExistence(timeout: 5))
        tap("クリスマス")
        app.buttons["保存"].tap()
        let deliver = app.buttons["deliver-Sora"]
        XCTAssertTrue(deliver.waitForExistence(timeout: 10), "保存したら、そのまま届けられる")
        deliver.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '届けました'")).firstMatch.waitForExistence(timeout: 30))
        sleep(1)
        shoot("gift-delivered")
        app.buttons["閉じる"].firstMatch.tap()

        tap("設定")
        tap("アカウントを削除")
        tap("削除する")
        XCTAssertTrue(app.staticTexts["ログインして名前とIDを決める"].waitForExistence(timeout: 30))
        XCTAssertFalse(app.staticTexts["@mi.nami\(tag)"].exists)
        tap("フレンド")
        XCTAssertTrue(app.staticTexts["プロフィールを設定してください"].waitForExistence(timeout: 5))
    }

    private func shoot(_ name: String) {
        guard let directory = environment["SHOT_DIR"] else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(directory)/\(name).png"))
    }

    /// エミュレータが要る。届いた申請を通報すると、相手はブロックされて一覧から消える
    func testReportingARequestRemovesIt() throws {
        guard environment["EMULATOR"] != nil else { throw XCTSkip("エミュレータを使うときだけ実行する") }
        let tag = String(Int.random(in: 10_000...99_999)), minami = "uitest-q\(tag)"
        launch(store: minami, account: "q\(tag)")
        tap("フレンド")
        tap("プロフィール設定へ")
        tap("Googleで続ける")
        type("q\(tag)x", into: "ユーザーID")
        type("Minami", into: "名前（ニックネーム）")
        tap("保存する")
        XCTAssertTrue(app.navigationBars["フレンド"].waitForExistence(timeout: 20))

        launch(store: "uitest-r\(tag)", account: "r\(tag)")
        tap("フレンド")
        tap("プロフィール設定へ")
        tap("Googleで続ける")
        type("Sora", into: "名前（ニックネーム）")
        tap("保存する")
        XCTAssertTrue(app.navigationBars["フレンド"].waitForExistence(timeout: 20))
        tap("フレンドを追加")
        type("q\(tag)x", into: "探すユーザーID")
        tap("Minamiさんに申請", timeout: 20)
        XCTAssertTrue(app.staticTexts["申請中"].waitForExistence(timeout: 20))

        launch(store: minami, account: "q\(tag)")
        tap("設定")
        app.staticTexts["ログインして名前とIDを決める"].firstMatch.tap()
        tap("Googleで続ける")
        tap("切り替える", timeout: 20)
        XCTAssertTrue(app.staticTexts["Googleでログイン中"].waitForExistence(timeout: 30))
        tap("フレンド")
        XCTAssertTrue(app.buttons["Soraさんを承認"].waitForExistence(timeout: 20))
        tap("Soraさんのメニュー")
        tap("通報する")
        let reason = app.alerts.buttons["嫌がらせ・迷惑行為"]
        XCTAssertTrue(reason.waitForExistence(timeout: 5))
        reason.tap()
        XCTAssertTrue(app.buttons["Soraさんを承認"].waitForNonExistence(timeout: 20))
        XCTAssertFalse(app.alerts["うまくいきませんでした"].exists)
    }

    /// エミュレータが要る。シミュレータにはカメラが無いので、読み取った内容だけを渡す
    func testScanningAQRCodeAddsAFriend() throws {
        guard environment["EMULATOR"] != nil else { throw XCTSkip("エミュレータを使うときだけ実行する") }
        let tag = String(Int.random(in: 10_000...99_999))
        func signUp(_ name: String) {
            tap("フレンド")
            tap("プロフィール設定へ")
            tap("Googleで続ける")
            type(name, into: "名前（ニックネーム）")
            tap("保存する")
            XCTAssertTrue(app.navigationBars["フレンド"].waitForExistence(timeout: 20))
            tap("フレンドを追加")
        }
        launch(store: "uitest-t\(tag)", account: "t\(tag)")
        signUp("Sora")
        tap("QRコードを読み取る")
        XCTAssertTrue(app.staticTexts["カメラを使えません"].waitForExistence(timeout: 5))
        sleep(1)
        shoot("scan-unavailable")
        app.buttons["閉じる"].firstMatch.tap()
        tap("自分のQRコードを見せる")
        let code = app.staticTexts["friend-code"].firstMatch
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        let link = "okuribako://friend/" + code.label.replacingOccurrences(of: "-", with: "")

        launch(store: "uitest-u\(tag)", account: "u\(tag)", qr: link)
        signUp("Minami")
        tap("QRコードを読み取る")
        XCTAssertTrue(app.alerts["Soraさんをフレンドに追加しますか？"].waitForExistence(timeout: 20))
        sleep(1)
        shoot("scan-confirm")
        app.alerts.buttons["追加"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["friend-Sora"].waitForExistence(timeout: 20))
    }
}
