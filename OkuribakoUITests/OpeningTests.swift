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
    }

    private func shoot(_ name: String) {
        guard let directory = ProcessInfo.processInfo.environment["SHOT_DIR"] else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(directory)/\(name).png"))
    }
}
