import XCTest

@MainActor
final class BoxFlowTests: XCTestCase {
    private var app: XCUIApplication!
    private let storeName = "uitest-\(UUID().uuidString)"

    override func setUp() async throws {
        continueAfterFailure = false
        app = launchApp()
    }

    func testClosedBoxRefusesAndShowsItsDate() {
        let sample = app.descendants(matching: .any)["box-サンプルの箱"]
        XCTAssertTrue(sample.waitForExistence(timeout: 10))
        shoot("list")
        app.swipeLeft()
        let closed = app.descendants(matching: .any)["box-3日後のおたのしみ"]
        XCTAssertTrue(closed.waitForExistence(timeout: 5))
        XCTAssertTrue(closed.label.contains("3日"), closed.label)
        closed.tap()
        expect(closed, toContain: "に開けられます")
        XCTAssertTrue(closed.label.contains("月"), closed.label)
        shoot("closed")
        expect(closed, toContain: "開ける日まで")
        XCTAssertTrue(closed.exists, "開封画面に移っていないこと")
    }

    func testCreatedBoxSurvivesRelaunchAndCanBeDeleted() {
        app.buttons["箱を作る"].firstMatch.tap()
        let save = app.buttons["保存"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertFalse(save.isEnabled, "タイトルが空なら保存できない")
        let title = app.textFields["タイトル"]
        title.tap()
        title.typeText("Merry Christmas")
        let message = app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue == 'メッセージ'")).firstMatch
        message.tap()
        message.typeText("Thank you")
        shoot("create")
        save.tap()

        let box = app.descendants(matching: .any)["box-Merry Christmas"]
        XCTAssertTrue(box.waitForExistence(timeout: 5))
        shoot("created")

        app.terminate()
        app = launchApp()
        app.tabBars.buttons["つくった"].tap()
        XCTAssertTrue(box.waitForExistence(timeout: 10))

        app.buttons["送る"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["ファイルで送る"].firstMatch.waitForExistence(timeout: 5))
        shoot("send")
        app.buttons["閉じる"].firstMatch.tap()

        app.buttons["その他"].firstMatch.tap()
        app.buttons["削除"].firstMatch.tap()
        let confirm = app.buttons.matching(identifier: "削除").firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(app.staticTexts["まだ箱がありません"].waitForExistence(timeout: 5))
        shoot("empty")
    }

    /// 書きかけの箱は、リンクが届いても、✕ を押しても、黙って消えない
    func testDraftIsNotLostSilently() {
        app.buttons["箱を作る"].firstMatch.tap()
        let title = app.textFields["タイトル"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("Draft")

        XCUIDevice.shared.system.open(URL(string: "okuribako://receive/K7QM3XPA")!)
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["開く"]
        // 結果の表示は 3 秒で消えるので、先に待つ。確認が出る環境では「開く」を押す
        let notice = app.staticTexts["notice"]
        if !notice.waitForExistence(timeout: 3), allow.exists {
            allow.tap()
            _ = notice.waitForExistence(timeout: 5)
        }
        shoot("draft-notice")
        XCTAssertTrue(notice.exists, "結果が見える")
        XCTAssertTrue(title.exists, "書きかけの画面が閉じていない")
        XCTAssertEqual(title.value as? String, "Draft")

        app.buttons["キャンセル"].firstMatch.tap()
        let discard = app.buttons["入力した内容を破棄"].firstMatch
        XCTAssertTrue(discard.waitForExistence(timeout: 5))
        shoot("discard")
        XCTAssertEqual(title.value as? String, "Draft")
        discard.tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
    }

    func testBoxWithPhoto() {
        app.buttons["箱を作る"].firstMatch.tap()
        let title = app.textFields["タイトル"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("Photo")
        app.descendants(matching: .any)["photo-picker"].firstMatch.tap()
        let photo = app.images.matching(NSPredicate(format: "identifier == 'PXGGridLayout-Info'")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 15))
        photo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["写真を外す"].waitForExistence(timeout: 15))
        shoot("create-photo")
        app.buttons["保存"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["box-Photo"].waitForExistence(timeout: 5))
    }

    // MARK: -

    private func launchApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["OKURIBAKO_TEST_STORE"] = storeName
        app.launch()
        return app
    }

    private func expect(_ element: XCUIElement, toContain text: String) {
        let matches = expectation(for: NSPredicate(format: "label CONTAINS %@", text), evaluatedWith: element)
        wait(for: [matches], timeout: 6)
    }

    /// 環境変数 SHOT_DIR があれば、その場所に画面を保存する
    private func shoot(_ name: String) {
        guard let directory = ProcessInfo.processInfo.environment["SHOT_DIR"] else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(directory)/\(name).png"))
    }
}
