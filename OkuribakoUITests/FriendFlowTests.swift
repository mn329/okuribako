import XCTest

/// 2 台の端末で、フレンドになる → 届ける → 受け取る → やめるを確かめる。
/// 端末ごとに同じ保存先とログインを使い続けるので、1 から 4 の順に実行する（1 と 3 は受け取る側、2 と 4 は送る側）
@MainActor
final class FriendFlowTests: XCTestCase {
    private var app: XCUIApplication!
    private var environment: [String: String] { ProcessInfo.processInfo.environment }

    private func launch(isFirst: Bool) throws {
        continueAfterFailure = false
        guard let run = environment["FRIEND_RUN"] else { throw XCTSkip("2 台を使うときだけ実行する") }
        app = XCUIApplication()
        app.launchEnvironment["OKURIBAKO_TEST_STORE"] = "friend-\(run)"
        if !isFirst { app.launchEnvironment["OKURIBAKO_KEEP_LOGIN"] = "1" }
        if environment["LIVE_FIREBASE"] == nil { app.launchArguments = ["-useFirebaseEmulator"] }
        app.launch()
    }

    private func join(as name: String) {
        app.buttons["フレンド"].firstMatch.tap()
        let field = app.textFields["名前（ニックネーム）"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText(name + "\n")
        shoot("friend-0-join")
        app.buttons["はじめる"].tap()
        XCTAssertTrue(app.staticTexts["friend-code"].waitForExistence(timeout: 20))
    }

    private func leave() {
        app.buttons["フレンド"].firstMatch.tap()
        let button = app.buttons["フレンド機能をやめる"]
        for _ in 0..<4 where !(button.exists && button.isHittable) { app.swipeUp() }
        button.tap()
        app.buttons["やめて情報を消す"].tap()
        XCTAssertTrue(app.textFields["名前（ニックネーム）"].waitForExistence(timeout: 30))
    }

    func testStep1ReceiverJoins() throws {
        try launch(isFirst: true)
        join(as: "Minami")
        shoot("friend-1-code")
        try app.staticTexts["friend-code"].label.write(toFile: XCTUnwrap(environment["CODE_FILE"]), atomically: true, encoding: .utf8)
    }

    func testStep2SenderAddsAndDelivers() throws {
        try launch(isFirst: true)
        join(as: "Aoi")
        let code = try String(contentsOfFile: XCTUnwrap(environment["CODE_FILE"]), encoding: .utf8)
        let field = app.textFields["相手のフレンドコード"]
        field.tap()
        field.typeText(code.replacingOccurrences(of: "-", with: "") + "\n")
        app.buttons["フレンドに追加"].tap()
        XCTAssertTrue(app.buttons["Minamiさんを外す"].waitForExistence(timeout: 20))
        shoot("friend-2-added")
        app.buttons["閉じる"].firstMatch.tap()

        app.buttons["箱を作る"].firstMatch.tap()
        let christmas = app.buttons["クリスマス"]
        XCTAssertTrue(christmas.waitForExistence(timeout: 10))
        christmas.tap()
        app.buttons["保存"].tap()
        XCTAssertTrue(app.buttons["送る"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["送る"].firstMatch.tap()
        let deliver = app.buttons["deliver-Minami"]
        XCTAssertTrue(deliver.waitForExistence(timeout: 10))
        deliver.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '届けました'")).firstMatch.waitForExistence(timeout: 30))
        sleep(1)
        shoot("friend-3-delivered")
    }

    func testStep3ReceiverGetsTheBox() throws {
        try launch(isFirst: false)
        // コードを入れなくても、開くだけで届く
        let card = app.descendants(matching: .any)["box-メリークリスマス"]
        XCTAssertTrue(card.waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts["notice"].exists)
        sleep(1)
        shoot("friend-4-received")
        app.buttons["フレンド"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Aoiさんを外す"].waitForExistence(timeout: 10), "追加された側の一覧にも載る")
        app.buttons["閉じる"].firstMatch.tap()
        leave()
    }

    func testStep4SenderCleansUp() throws {
        try launch(isFirst: false)
        app.tabBars.buttons["つくった"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["box-メリークリスマス"].waitForExistence(timeout: 10))
        app.buttons["その他"].firstMatch.tap()
        app.buttons["削除"].firstMatch.tap()
        let confirm = app.buttons.matching(identifier: "削除").firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(app.descendants(matching: .any)["box-メリークリスマス"].waitForNonExistence(timeout: 20))
        leave()
    }

    private func shoot(_ name: String) {
        guard let directory = environment["SHOT_DIR"] else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(directory)/\(name).png"))
    }
}
