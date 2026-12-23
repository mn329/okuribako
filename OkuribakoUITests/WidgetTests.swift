import XCTest

/// ウィジェットをホーム画面に置いて、見た目とタップを確かめる
@MainActor
final class WidgetTests: XCTestCase {
    func testWidgetOnHomeScreen() throws {
        continueAfterFailure = false
        try XCTSkipIf(ProcessInfo.processInfo.environment["SHOT_DIR"] == nil, "ホーム画面を変えるので、撮影するときだけ実行する")
        let app = XCUIApplication()
        app.launchEnvironment["OKURIBAKO_TEST_STORE"] = "uitest-\(UUID().uuidString)"
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["box-サンプルの箱"].waitForExistence(timeout: 10))
        // 開けられる箱を消すと、次の箱までの残り日数が出る
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH '「' AND label ENDSWITH '」のメニュー'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["箱を削除"].waitForExistence(timeout: 5))
        app.buttons["箱を削除"].tap()
        let confirm = app.buttons.matching(identifier: "削除").firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(app.descendants(matching: .any)["box-サンプルの箱"].waitForNonExistence(timeout: 5))
        app.tabBars.buttons["つくった"].tap()

        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let icon = springboard.icons["おくりばこ"].firstMatch
        XCTAssertTrue(icon.waitForExistence(timeout: 5))
        for (size, name) in [("小型のウィジェット", "widget-2-small"), ("中型のウィジェット", "widget-3-medium")] {
            icon.press(forDuration: 1.5)
            let button = springboard.buttons[size]
            XCTAssertTrue(button.waitForExistence(timeout: 5))
            button.tap()
            sleep(4)
            shoot(name)
        }
        let widget = springboard.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '開ける日まであと3日'")).firstMatch
        XCTAssertTrue(widget.waitForExistence(timeout: 5))

        // 押すと、「とどいた」のその箱が目の前に出る
        icon.tap()
        let card = app.descendants(matching: .any)["box-3日後のおたのしみ"]
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        XCTAssertTrue(card.isHittable)

        XCUIDevice.shared.press(.home)
        icon.press(forDuration: 1.5)
        springboard.buttons["アプリアイコン"].tap()
    }

    private func shoot(_ name: String) {
        guard let directory = ProcessInfo.processInfo.environment["SHOT_DIR"] else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(directory)/\(name).png"))
    }
}
