import XCTest

@MainActor
final class OpeningTests: XCTestCase {
    func testHoldToOpen() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["OKURIBAKO_TEST_STORE"] = "uitest-\(UUID().uuidString)"
        app.launch()
        let card = app.descendants(matching: .any)["box-サンプルの箱"]
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        card.tap()
        let box = app.descendants(matching: .any)["gift-box"]
        XCTAssertTrue(app.staticTexts["長押しで開ける"].waitForExistence(timeout: 10))
        sleep(1)
        shoot("open-1-idle")

        // 途中で離すと戻る
        box.press(forDuration: 0.6)
        XCTAssertTrue(app.staticTexts["長押しで開ける"].waitForExistence(timeout: 3))

        box.press(forDuration: 1.5)
        XCTAssertTrue(app.staticTexts["開けてくれてありがとう。大切な日に、こんなふうにメッセージが届きます。"].waitForExistence(timeout: 10))
        sleep(4)
        shoot("open-9-letter")

        app.buttons["閉じる"].firstMatch.tap()
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertTrue(card.label.contains("ひらいた箱"), card.label)

        // もう一度開けるときも、勝手に開かず、長押しから始まる
        card.tap()
        XCTAssertTrue(app.staticTexts["長押しで開ける"].waitForExistence(timeout: 5))
        sleep(4)
        let letter = app.staticTexts["開けてくれてありがとう。大切な日に、こんなふうにメッセージが届きます。"]
        XCTAssertTrue(app.staticTexts["長押しで開ける"].exists, "触るまで待っている")
        XCTAssertFalse(letter.exists)
        box.press(forDuration: 1.5)
        XCTAssertTrue(letter.waitForExistence(timeout: 10))
    }

    /// 記事と README に載せる画面
    func testArticleScreenshots() {
        let app = XCUIApplication()
        app.launchEnvironment["OKURIBAKO_TEST_STORE"] = "uitest-\(UUID().uuidString)"
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["box-サンプルの箱"].waitForExistence(timeout: 10))
        app.swipeLeft()
        sleep(2)
        shoot("article-list")
        app.descendants(matching: .any)["box-3日後のおたのしみ"].tap()
        sleep(1)
        shoot("article-closed")
        app.buttons["箱を作る"].firstMatch.tap()
        let title = app.textFields["タイトル"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("メリークリスマス")
        let message = app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue == 'メッセージ'")).firstMatch
        message.tap()
        message.typeText("いつもありがとう。来年もよろしくね。")
        app.navigationBars.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 1.6)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        sleep(1)
        shoot("article-create")
    }

    private func shoot(_ name: String) {
        guard let directory = ProcessInfo.processInfo.environment["SHOT_DIR"] else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(directory)/\(name).png"))
    }
}
