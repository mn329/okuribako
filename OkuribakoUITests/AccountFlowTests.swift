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
        XCTAssertTrue(app.navigationBars["ユーザー設定"].waitForExistence(timeout: 5))
        shoot("setup")
        // 途中で閉じても、次に開いたときにまた出る
        launch(store: store)
        tap("スキップ")
        tap("あとで")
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

        launch(store: minami, account: "m\(tag)")
        tap("設定")
        type("Minami", into: "名前（ニックネーム）")
        tap("登録する")
        XCTAssertTrue(app.buttons["名前を変える"].waitForExistence(timeout: 20))
        tap("Googleで続ける")
        XCTAssertTrue(app.staticTexts["Googleでログイン中"].waitForExistence(timeout: 20))
        type("minami\(tag)", into: "ユーザーID")
        app.switches["検索で見つかるようにする"].firstMatch.switches.firstMatch.tap()
        tap("ユーザーIDを保存")
        XCTAssertTrue(app.buttons["ユーザーIDを保存"].wait(for: \.isEnabled, toEqual: false, timeout: 20))
        sleep(2)
        XCTAssertFalse(app.alerts.firstMatch.exists)
        shoot("settings")

        launch(store: aoi, account: "a\(tag)")
        tap("フレンド")
        type("Aoi", into: "名前（ニックネーム）")
        tap("登録する")
        XCTAssertTrue(app.staticTexts["friend-code"].waitForExistence(timeout: 20))
        tap("Googleで続ける", timeout: 5)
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
        tap("閉じる")
        tap("フレンド")
        XCTAssertTrue(app.buttons["Aoiさんを承認"].waitForExistence(timeout: 20))
        shoot("request")
        tap("Aoiさんを承認")
        let friend = app.buttons["Aoiさんを外す"]
        XCTAssertTrue(friend.waitForExistence(timeout: 20))

        tap("閉じる")
        tap("設定")
        tap("アカウントを削除")
        tap("本人確認をして削除")
        XCTAssertTrue(app.buttons["Googleで続ける"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["登録する"].exists)
    }

    private func shoot(_ name: String) {
        guard let directory = environment["SHOT_DIR"] else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(directory)/\(name).png"))
    }
}
