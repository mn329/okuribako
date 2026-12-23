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

    /// 思い出を選ぶ → 浮かぶ → 手紙の下に並ぶ → 大きく見る
    func testMemoriesFloatAndStayInTheLetter() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["OKURIBAKO_TEST_STORE"] = "uitest-\(UUID().uuidString)"
        app.launch()
        app.buttons["箱を作る"].firstMatch.tap()
        let title = app.textFields["タイトル"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("思い出の箱")
        app.buttons["入力を終える"].tap()
        app.descendants(matching: .any)["memory-picker"].firstMatch.tap()
        let photos = app.images.matching(NSPredicate(format: "identifier == 'PXGGridLayout-Info'"))
        XCTAssertTrue(photos.firstMatch.waitForExistence(timeout: 20))
        let count = min(6, photos.count)
        for index in 0..<count { photos.element(boundBy: index).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        shoot("memories-0-picker")
        app.navigationBars.buttons.matching(NSPredicate(format: "label IN {'追加', '完了', 'Add', 'Done'}")).firstMatch.tap()
        XCTAssertTrue(app.buttons["思い出の写真 1を外す"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["思い出の写真 \(count)を外す"].exists)
        shoot("memories-1-create")
        app.buttons["保存"].tap()

        let card = app.descendants(matching: .any)["box-思い出の箱"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        sleep(1)
        card.tap()
        XCTAssertTrue(app.staticTexts["長押しで開ける"].waitForExistence(timeout: 10))
        app.descendants(matching: .any)["gift-box"].press(forDuration: 1.5)
        XCTAssertTrue(app.descendants(matching: .any)["memory-cloud"].waitForExistence(timeout: 5))
        let first = app.buttons["思い出の写真 1"]
        XCTAssertTrue(first.waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["思い出の写真 \(count)"].exists)
        sleep(4)
        shoot("memories-2-letter")
        if !first.isHittable { app.swipeUp() }
        first.tap()
        XCTAssertTrue(app.images["思い出の写真 1"].waitForExistence(timeout: 5))
        sleep(1)
        shoot("memories-3-viewer")
    }

    /// 記事に載せる、写真入りの箱。先に写真を 6 枚、思い出 5 枚を逆順に、メインを最後に入れておく
    func testArticlePhotos() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["ARTICLE_PHOTOS"] != nil, "記事の撮影のときだけ")
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["OKURIBAKO_TEST_STORE"] = "uitest-\(UUID().uuidString)"
        app.launch()
        app.buttons["箱を作る"].firstMatch.tap()
        // テンプレートのクリスマスは 25 日まで開かないので、今日開ける箱に同じ文面を入れる
        let title = app.textFields["タイトル"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("メリークリスマス")
        let message = app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue == 'メッセージ'")).firstMatch
        message.tap()
        message.typeText("今年も一緒に過ごしてくれてありがとう。来年もよろしくね。")
        app.buttons["入力を終える"].tap()
        let photos = app.images.matching(NSPredicate(format: "identifier == 'PXGGridLayout-Info'"))
        let mainPicker = app.descendants(matching: .any)["photo-picker"].firstMatch
        if !mainPicker.isHittable { app.swipeUp(velocity: .slow) }
        mainPicker.tap()
        XCTAssertTrue(photos.firstMatch.waitForExistence(timeout: 20))
        sleep(1)
        shoot("article-photo-picker")
        photos.element(boundBy: 5).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["メインの写真を外す"].waitForExistence(timeout: 20))
        app.descendants(matching: .any)["memory-picker"].firstMatch.tap()
        XCTAssertTrue(photos.firstMatch.waitForExistence(timeout: 20))
        for index in (0...4).reversed() { photos.element(boundBy: index).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        app.navigationBars.buttons.matching(NSPredicate(format: "label IN {'追加', '完了', 'Add', 'Done'}")).firstMatch.tap()
        XCTAssertTrue(app.buttons["思い出の写真 5を外す"].waitForExistence(timeout: 30))
        sleep(1)
        shoot("article-photo-form")
        for name in ["便箋 夜空", "演出 雪"] {
            let choice = app.buttons[name]
            for _ in 0..<5 where !(choice.exists && choice.isHittable) { app.swipeUp(velocity: .slow) }
            choice.tap()
        }
        app.buttons["保存"].tap()

        let card = app.descendants(matching: .any)["box-メリークリスマス"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        sleep(1)
        card.tap()
        XCTAssertTrue(app.staticTexts["長押しで開ける"].waitForExistence(timeout: 10))
        app.descendants(matching: .any)["gift-box"].press(forDuration: 1.5)
        XCTAssertTrue(app.buttons["思い出の写真 1"].waitForExistence(timeout: 20))
        sleep(4)
        shoot("article-photo-letter")
        app.buttons["カードを保存"].tap()
        XCTAssertTrue(app.images["保存する画像"].waitForExistence(timeout: 10))
        sleep(1)
        shoot("article-photo-save")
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
