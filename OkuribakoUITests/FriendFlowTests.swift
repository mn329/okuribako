import XCTest

/// 2 台の端末で、ログインしてフレンドになる → 届ける → 受け取る → アカウントを消す、を確かめる（エミュレータだけ）。
/// 端末ごとに同じ保存先とログインを使い続けるので、1 から 4 の順に実行する（1 と 3 は受け取る側、2 と 4 は送る側）
@MainActor
final class FriendFlowTests: XCTestCase {
    private var app: XCUIApplication!
    private var environment: [String: String] { ProcessInfo.processInfo.environment }

    private enum Person: String { case receiver, sender }

    private func launch(as person: Person, isFirst: Bool, checksInBackground: Bool = false) throws {
        continueAfterFailure = false
        guard let run = environment["FRIEND_RUN"] else { throw XCTSkip("2 台を使うときだけ実行する") }
        app = XCUIApplication()
        app.launchEnvironment["OKURIBAKO_TEST_STORE"] = "friend-\(run)"
        if !isFirst { app.launchEnvironment["OKURIBAKO_KEEP_LOGIN"] = "1" }
        if checksInBackground { app.launchEnvironment["OKURIBAKO_BACKGROUND_CHECK"] = "1" }
        app.launchEnvironment["OKURIBAKO_TEST_ACCOUNT"] = "\(person.rawValue)-\(run)"
        app.launchArguments = ["-useFirebaseEmulator"]
        app.launch()
    }

    private func join(as name: String) {
        app.buttons["フレンド"].firstMatch.tap()
        app.buttons["プロフィール設定へ"].firstMatch.tap()
        let google = app.buttons["Googleで続ける"].firstMatch
        XCTAssertTrue(google.waitForExistence(timeout: 10))
        google.tap()
        let field = app.textFields["名前（ニックネーム）"]
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap()
        field.typeText(name + "\n")
        shoot("friend-0-join")
        app.buttons["保存する"].tap()
        XCTAssertTrue(app.buttons["フレンドを追加"].firstMatch.waitForExistence(timeout: 20))
    }

    private func deleteAccount() {
        app.buttons["設定"].firstMatch.tap()
        let button = app.buttons["アカウントを削除"]
        _ = button.waitForExistence(timeout: 5)
        for _ in 0..<4 where !(button.exists && button.isHittable) { app.swipeUp() }
        button.tap()
        app.buttons["削除する"].tap()
        XCTAssertTrue(app.staticTexts["ログインして名前とIDを決める"].waitForExistence(timeout: 30))
    }

    func testStep1ReceiverJoins() throws {
        try launch(as: .receiver, isFirst: true)
        join(as: "Minami")
        app.buttons["フレンドを追加"].firstMatch.tap()
        app.buttons["自分のQRコードを見せる"].tap()
        XCTAssertTrue(app.staticTexts["friend-code"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.images["フレンドになるための QR コード"].exists)
        sleep(1)
        shoot("friend-1-code")
        try app.staticTexts["friend-code"].label.write(toFile: XCTUnwrap(environment["CODE_FILE"]), atomically: true, encoding: .utf8)
    }

    func testStep2SenderAddsAndDelivers() throws {
        try launch(as: .sender, isFirst: true)
        join(as: "Sora")
        let code = try String(contentsOfFile: XCTUnwrap(environment["CODE_FILE"]), encoding: .utf8)
        app.buttons["フレンドを追加"].firstMatch.tap()
        let field = app.textFields["相手のフレンドコード"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(code.replacingOccurrences(of: "-", with: "") + "\n")
        app.buttons["フレンドに追加"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'friend-'")).firstMatch.waitForExistence(timeout: 20))
        shoot("friend-2-added")

        deliverABox()
    }

    private func deliverABox() {
        app.tabBars.buttons["つくった"].tap()
        app.buttons.matching(NSPredicate(format: "label == '箱を作る'")).firstMatch.tap()
        let christmas = app.buttons["クリスマス"]
        XCTAssertTrue(christmas.waitForExistence(timeout: 10))
        christmas.tap()
        app.buttons["保存"].tap()
        XCTAssertTrue(app.buttons["送る"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["送る"].firstMatch.tap()
        let deliver = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'deliver-'")).firstMatch
        XCTAssertTrue(deliver.waitForExistence(timeout: 10))
        deliver.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '届けました'")).firstMatch.waitForExistence(timeout: 30))
        sleep(1)
        shoot("friend-3-delivered")
    }

    func testStep3ReceiverGetsTheBox() throws {
        try launch(as: .receiver, isFirst: false, checksInBackground: true)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.buttons.matching(NSPredicate(format: "label IN {'許可', 'Allow'}")).firstMatch
        if allow.waitForExistence(timeout: 10) { allow.tap() }
        // 閉じているあいだに届いて、通知が出る。押すと、その箱が目の前にある
        XCUIDevice.shared.press(.home)
        let gift = springboard.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Soraさんからプレゼントが届きました'")).firstMatch
        XCTAssertTrue(gift.waitForExistence(timeout: 30))
        sleep(1) // バナーが下りきってから撮る
        shoot("notification")
        gift.tap()
        let card = app.descendants(matching: .any)["box-メリークリスマス"]
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        sleep(1)
        shoot("friend-4-received")
        app.buttons["フレンド"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["friend-Sora"].firstMatch.waitForExistence(timeout: 10), "追加された側の一覧にも載る")
        deleteAccount()
    }

    func testStep4SenderCleansUp() throws {
        try launch(as: .sender, isFirst: false)
        app.tabBars.buttons["つくった"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["box-メリークリスマス"].waitForExistence(timeout: 10))
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH '「' AND label ENDSWITH '」のメニュー'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["箱を削除"].waitForExistence(timeout: 5))
        app.buttons["箱を削除"].tap()
        let confirm = app.buttons.matching(identifier: "削除").firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(app.descendants(matching: .any)["box-メリークリスマス"].waitForNonExistence(timeout: 20))
        deleteAccount()
    }

    private func shoot(_ name: String) {
        guard let directory = environment["SHOT_DIR"] else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(directory)/\(name).png"))
    }
}
