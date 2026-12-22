import XCTest

/// エミュレータにつないで、2 台の端末で送る → 受け取る → 開けるを確かめる。
/// コードは、両方の端末から見えるファイル（環境変数 CODE_FILE）で受け渡す
@MainActor
final class DeliveryFlowTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        try XCTSkipIf(codeFile == nil, "エミュレータを使うときだけ実行する")
        app = XCUIApplication()
        app.launchEnvironment["OKURIBAKO_TEST_STORE"] = "uitest-\(UUID().uuidString)"
        // LIVE_FIREBASE があれば、本番のプロジェクトにつなぐ
        if ProcessInfo.processInfo.environment["LIVE_FIREBASE"] == nil { app.launchArguments = ["-useFirebaseEmulator"] }
        app.launch()
    }

    func testSend() throws {
        app.buttons["箱を作る"].firstMatch.tap()
        let title = app.textFields["タイトル"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap()
        title.typeText("メリークリスマス")
        app.buttons["入力を終える"].tap()
        app.descendants(matching: .any)["photo-picker"].firstMatch.tap()
        let photo = app.images.matching(NSPredicate(format: "identifier == 'PXGGridLayout-Info'")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 20))
        photo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["メインの写真を外す"].waitForExistence(timeout: 20))
        app.descendants(matching: .any)["memory-picker"].firstMatch.tap()
        let memories = app.images.matching(NSPredicate(format: "identifier == 'PXGGridLayout-Info'"))
        XCTAssertTrue(memories.firstMatch.waitForExistence(timeout: 20))
        for index in 0..<2 { memories.element(boundBy: index).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        app.navigationBars.buttons.matching(NSPredicate(format: "label IN {'追加', '完了', 'Add', 'Done'}")).firstMatch.tap()
        XCTAssertTrue(app.buttons["思い出の写真 2を外す"].waitForExistence(timeout: 30))
        app.buttons["保存"].tap()
        XCTAssertTrue(app.buttons["送る"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["送る"].firstMatch.tap()
        app.buttons["コードで送る"].firstMatch.tap()
        let code = app.staticTexts["share-code"]
        XCTAssertTrue(code.waitForExistence(timeout: 20))
        shoot("deliver-1-sent")
        try code.label.write(toFile: codeFile!, atomically: true, encoding: .utf8)
    }

    func testReceiveAndOpen() throws {
        let code = try String(contentsOfFile: codeFile!, encoding: .utf8)
        app.buttons["受け取る"].firstMatch.tap()
        let field = app.textFields["コード"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText(code.lowercased().replacingOccurrences(of: "-", with: ""))
        shoot("deliver-2-code")
        app.buttons["receive-by-code"].tap()

        let card = app.descendants(matching: .any)["box-メリークリスマス"]
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        sleep(1)
        shoot("deliver-3-received")
        card.tap()
        XCTAssertTrue(app.staticTexts["長押しで開ける"].waitForExistence(timeout: 20))
        app.descendants(matching: .any)["gift-box"].press(forDuration: 1.5)
        XCTAssertTrue(app.images["箱に入っていた写真"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["思い出の写真 2"].waitForExistence(timeout: 10), "思い出も届いている")
        sleep(4)
        shoot("deliver-4-opened")
    }

    private var codeFile: String? { ProcessInfo.processInfo.environment["CODE_FILE"] }

    private func shoot(_ name: String) {
        guard let directory = ProcessInfo.processInfo.environment["SHOT_DIR"] else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(directory)/\(name).png"))
    }
}
