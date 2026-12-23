import XCTest

/// 初めて開いたときの画面と、アカウント・検索・承認の通し
@MainActor
final class AccountFlowTests: XCTestCase {
    private var app: XCUIApplication!
    private var environment: [String: String] { ProcessInfo.processInfo.environment }

    override func setUp() async throws { continueAfterFailure = false }

    private func launch(store: String, account: String? = nil, isOnboarding: Bool = false) {
        app?.terminate()
        app = XCUIApplication()
        app.launchEnvironment["OKURIBAKO_TEST_STORE"] = store
        if isOnboarding { app.launchEnvironment["OKURIBAKO_ONBOARDING"] = "1" }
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
        tap("チュートリアルを見る")
        tap("スキップ")
        XCTAssertTrue(app.navigationBars["設定"].waitForExistence(timeout: 5))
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
        type("minami\(tag)", into: "ユーザーID")
        sleep(1)
        shoot("profile")
        tap("始める")
        XCTAssertTrue(app.descendants(matching: .any)["box-サンプルの箱"].waitForExistence(timeout: 20))
        tap("設定")
        XCTAssertTrue(app.staticTexts["Googleでログイン中"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["@minami\(tag)"].exists)
        shoot("settings")

        // 編集して、右上から保存する
        app.staticTexts["@minami\(tag)"].firstMatch.tap()
        let save = app.navigationBars["プロフィール"].buttons["保存する"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertFalse(save.isEnabled, "変えるまでは押せない")
        type("と旅", into: "ひとこと")
        sleep(1)
        shoot("profile-edit")
        save.tap()
        XCTAssertTrue(app.navigationBars["設定"].waitForExistence(timeout: 20), "保存したら戻る")

        launch(store: aoi, account: "a\(tag)")
        tap("フレンド")
        tap("Googleで続ける")
        type("aoi\(tag)", into: "ユーザーID")
        type("Aoi", into: "名前（ニックネーム）")
        tap("登録する")
        XCTAssertTrue(app.buttons["友だちを招待"].waitForExistence(timeout: 20))
        tap("フレンドを追加")
        type("nami\(tag)", into: "探すユーザーID")
        tap("Minamiさんに申請", timeout: 20)
        XCTAssertTrue(app.staticTexts["申請中"].waitForExistence(timeout: 20))
        shoot("search")

        // 起動し直すとログインが消えるので、もう使われているアカウントとして入り直す
        launch(store: minami, account: "m\(tag)")
        tap("設定")
        tap("Googleで続ける")
        tap("このアカウントに切り替える", timeout: 20)
        XCTAssertTrue(app.staticTexts["Googleでログイン中"].waitForExistence(timeout: 30))
        tap("フレンド")
        XCTAssertTrue(app.buttons["Aoiさんを承認"].waitForExistence(timeout: 20))
        shoot("request")
        tap("Aoiさんを承認")
        let friend = app.descendants(matching: .any)["friend-Aoi"].firstMatch
        XCTAssertTrue(friend.waitForExistence(timeout: 20))
        shoot("friends")

        // 相手のページから、箱を作って贈る
        friend.tap()
        XCTAssertTrue(app.buttons["箱を作って贈る"].waitForExistence(timeout: 5))
        sleep(1)
        shoot("friend-detail")
        tap("箱を作って贈る")
        XCTAssertTrue(app.navigationBars["Aoiさんへの箱"].waitForExistence(timeout: 5))
        tap("クリスマス")
        app.buttons["保存"].tap()
        let deliver = app.buttons["deliver-Aoi"]
        XCTAssertTrue(deliver.waitForExistence(timeout: 10), "保存したら、そのまま届けられる")
        deliver.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '届けました'")).firstMatch.waitForExistence(timeout: 30))
        sleep(1)
        shoot("gift-delivered")
        app.buttons["閉じる"].firstMatch.tap()

        tap("設定")
        tap("アカウントを削除")
        tap("本人確認をして削除")
        XCTAssertTrue(app.buttons["Googleで続ける"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'プロフィールを作る'")).firstMatch.waitForExistence(timeout: 5))
    }

    private func shoot(_ name: String) {
        guard let directory = environment["SHOT_DIR"] else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(directory)/\(name).png"))
    }
}
