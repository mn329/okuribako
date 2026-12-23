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
        let file = app.descendants(matching: .any)["ファイルで送る"].firstMatch, code = app.buttons["コードで送る"]
        XCTAssertTrue(code.waitForExistence(timeout: 5) || file.exists)
        XCTAssertNotEqual(code.exists, file.exists, "ファイルは、コードを使えないビルドだけ")
        shoot("send")
        app.buttons["閉じる"].firstMatch.tap()

        app.buttons.matching(NSPredicate(format: "label BEGINSWITH '「' AND label ENDSWITH '」のメニュー'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["箱を削除"].waitForExistence(timeout: 5))
        sleep(1)
        shoot("card-menu")
        app.buttons["箱を削除"].tap()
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
        var isShown = notice.waitForExistence(timeout: 3)
        if !isShown, allow.exists { allow.tap() }
        // 結果はサーバーに聞くので、返事が遅いこともある
        if !isShown { isShown = notice.waitForExistence(timeout: 15) }
        shoot("draft-notice")
        XCTAssertTrue(isShown, "結果が見える")
        XCTAssertTrue(title.exists, "書きかけの画面が閉じていない")
        XCTAssertEqual(title.value as? String, "Draft")

        app.buttons["キャンセル"].firstMatch.tap()
        let discard = app.alerts.buttons["消す"].firstMatch
        XCTAssertTrue(discard.waitForExistence(timeout: 5))
        shoot("discard")
        XCTAssertEqual(title.value as? String, "Draft")
        discard.tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
    }

    /// テンプレートで入力が埋まり、切り替えても自分で書いた文は残る
    func testTemplateFillsTheForm() {
        app.buttons["箱を作る"].firstMatch.tap()
        let title = app.textFields["タイトル"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        app.buttons["クリスマス"].tap()
        XCTAssertEqual(title.value as? String, "メリークリスマス")
        sleep(1)
        shoot("template")
        title.tap()
        title.typeText("2026")
        app.buttons["入力を終える"].tap()
        app.swipeDown() // 入力中は、ことばの欄が上に寄っている
        app.buttons["誕生日"].tap()
        XCTAssertTrue((title.value as? String ?? "").contains("2026"))
        let message = app.descendants(matching: .any).matching(NSPredicate(format: "value BEGINSWITH 'お誕生日おめでとう'")).firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 3))
        app.buttons["保存"].tap()
        XCTAssertTrue(app.tabBars.buttons["つくった"].waitForExistence(timeout: 5))
    }

    /// 10 色から選べて、選んだ色の箱が開く
    func testPicksANewColor() {
        app.buttons["箱を作る"].firstMatch.tap()
        let title = app.textFields["タイトル"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("Color")
        app.buttons["入力を終える"].tap() // キーボードを閉じないと、なぞってもスクロールしない
        revealColors()
        for name in ["赤", "ピンク", "オレンジ", "金", "緑", "水色", "青", "紫", "シルバー", "黒"] {
            XCTAssertTrue(app.buttons[name].isHittable, name)
            app.buttons[name].tap()
            XCTAssertTrue(app.buttons[name].isSelected, name)
        }
        shoot("color-0-picker")
        app.swipeDown()
        for name in ["黒", "シルバー", "ピンク", "オレンジ", "水色"] {
            revealColors()
            app.buttons[name].tap()
            app.swipeDown()
            sleep(1)
            shoot("color-\(name)")
        }
        revealColors()
        app.buttons["黒"].tap()
        app.buttons["保存"].tap()
        let card = app.descendants(matching: .any)["box-Color"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        sleep(1)
        shoot("color-card")
        card.tap()
        XCTAssertTrue(app.staticTexts["長押しで開ける"].waitForExistence(timeout: 10))
        sleep(1)
        shoot("color-box")
    }

    private func revealColors() {
        for _ in 0..<4 where !(app.buttons["黒"].exists && app.buttons["黒"].isHittable) { app.swipeUp() }
    }

    /// 開ける日より前でも、テンプレートの仕上がりを見られる
    func testPreviewsTheChristmasLetter() {
        app.buttons["箱を作る"].firstMatch.tap()
        XCTAssertTrue(app.buttons["クリスマス"].waitForExistence(timeout: 5))
        app.buttons["クリスマス"].tap()
        for _ in 0..<5 where !(app.buttons["letter-sample"].exists && app.buttons["letter-sample"].isHittable) { app.swipeUp() }
        sleep(1)
        shoot("template-customize")
        app.buttons["letter-sample"].tap()
        XCTAssertTrue(app.buttons["プレビューを閉じる"].waitForExistence(timeout: 5))
        sleep(7)
        shoot("template-snow")
        app.buttons["プレビューを閉じる"].tap()
        XCTAssertTrue(app.buttons["保存"].waitForExistence(timeout: 5))
    }

    /// 選んだ写真は × で 1 枚ずつ外せて、残りはそのまま。あとから足すこともできる
    func testRemovesPhotosOneByOne() {
        app.buttons["箱を作る"].firstMatch.tap()
        XCTAssertTrue(app.textFields["タイトル"].waitForExistence(timeout: 5))
        let photos = app.images.matching(NSPredicate(format: "identifier == 'PXGGridLayout-Info'"))
        let done = app.navigationBars.buttons.matching(NSPredicate(format: "label IN {'追加', '完了', 'Add', 'Done'}")).firstMatch
        app.swipeUp()
        app.descendants(matching: .any)["photo-picker"].firstMatch.tap()
        XCTAssertTrue(photos.firstMatch.waitForExistence(timeout: 20))
        photos.element(boundBy: 0).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["メインの写真を外す"].waitForExistence(timeout: 20))

        app.descendants(matching: .any)["memory-picker"].firstMatch.tap()
        XCTAssertTrue(photos.firstMatch.waitForExistence(timeout: 20))
        for index in 1...3 { photos.element(boundBy: index).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        done.tap()
        XCTAssertTrue(app.buttons["思い出の写真 3を外す"].waitForExistence(timeout: 30))
        sleep(1)
        shoot("photos-1-tiles")
        app.buttons["思い出の写真 2を外す"].tap()
        XCTAssertTrue(app.buttons["思い出の写真 3を外す"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["思い出の写真 2を外す"].exists)
        XCTAssertTrue(app.buttons["メインの写真を外す"].exists)

        // もう一度開くと、残した 2 枚が選ばれたままになっている
        app.descendants(matching: .any)["memory-picker"].firstMatch.tap()
        XCTAssertTrue(photos.firstMatch.waitForExistence(timeout: 20))
        sleep(1)
        shoot("photos-2-again")
        photos.element(boundBy: 4).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        done.tap()
        XCTAssertTrue(app.buttons["思い出の写真 3を外す"].waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["思い出の写真 4を外す"].exists)

        app.buttons["メインの写真を外す"].tap()
        XCTAssertTrue(app.buttons["メインの写真を外す"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["思い出の写真 3を外す"].exists)
    }

    /// 便箋・書体・演出を選び、プレビューで確かめてから開ける
    func testCustomizesTheLetter() {
        app.buttons["箱を作る"].firstMatch.tap()
        let title = app.textFields["タイトル"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        app.buttons["誕生日"].tap()
        for _ in 0..<5 where !(app.buttons["演出 雪"].exists && app.buttons["演出 雪"].isHittable) { app.swipeUp() }
        XCTAssertTrue(app.buttons["演出 紙吹雪"].isSelected, "テンプレートに合わせて選ばれる")
        app.buttons["演出 雪"].tap()
        app.buttons["明朝"].tap()
        sleep(1)
        shoot("letter-0-form")
        app.buttons["便箋 夜空"].tap()
        XCTAssertTrue(app.buttons["便箋 夜空"].isSelected)
        app.buttons["letter-sample"].tap()
        XCTAssertTrue(app.buttons["プレビューを閉じる"].waitForExistence(timeout: 5))
        sleep(6)
        shoot("letter-1-night")
        app.buttons["プレビューを閉じる"].tap()
        for (paper, effect) in [("生成り", "雪"), ("桜色", "花びら")] {
            app.buttons["便箋 \(paper)"].tap()
            app.buttons["演出 \(effect)"].tap()
            app.buttons["letter-sample"].tap()
            XCTAssertTrue(app.buttons["プレビューを閉じる"].waitForExistence(timeout: 5))
            sleep(6)
            shoot("letter-2-\(effect)")
            app.buttons["プレビューを閉じる"].tap()
        }
        app.buttons["保存"].tap()
        let card = app.descendants(matching: .any)["box-お誕生日おめでとう"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        card.tap()
        let box = app.descendants(matching: .any)["gift-box"]
        XCTAssertTrue(app.staticTexts["長押しで開ける"].waitForExistence(timeout: 10))
        box.press(forDuration: 1.6)
        XCTAssertTrue(app.buttons["送る"].waitForExistence(timeout: 15))
        sleep(6)
        shoot("letter-3-opened")
        app.buttons["カードを保存"].tap()
        XCTAssertTrue(app.images["保存する画像"].waitForExistence(timeout: 10), "保存する前に、仕上がりが見える")
        sleep(1)
        shoot("save-preview")
        app.buttons["共有"].tap()
        let shareSheet = app.otherElements["ActivityListView"]
        XCTAssertTrue(shareSheet.waitForExistence(timeout: 15), "ほかのアプリへ渡せる")
        sleep(2)
        shoot("save-share")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap() // 外側を押して閉じる
        XCTAssertTrue(shareSheet.waitForNonExistence(timeout: 5))
        app.buttons["ストーリーズ"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Instagram'")).firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.images["保存する画像"].isHittable && app.buttons["共有"].isEnabled)
        sleep(1)
        shoot("save-story")
        app.buttons["写真に保存"].tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons.matching(NSPredicate(format: "label IN {'許可', '追加を許可', 'OK', 'Allow'}")).firstMatch
        // 一度許可していれば、確認は出ずにすぐ保存される。表示は 3 秒で消えるので、先に待つ
        let saved = app.staticTexts["写真に保存しました"]
        var isSaved = false
        for _ in 0..<15 {
            isSaved = saved.waitForExistence(timeout: 1)
            if isSaved { break }
            if allow.exists { allow.tap() }
        }
        XCTAssertTrue(isSaved)
        XCTAssertFalse(app.buttons["写真に保存"].exists, "保存したら手紙に戻る")
        shoot("letter-4-saved")
    }

    /// 消した箱のウィジェットを押しても、エラーを出さずに一覧を開く
    func testUnknownBoxLinkIsHarmless() {
        XCUIDevice.shared.system.open(URL(string: "okuribako://box/5C7B0C0E-7C7B-4B1C-9F6E-0D8C3C1B2A11")!)
        sleep(2)
        XCTAssertTrue(app.descendants(matching: .any)["box-サンプルの箱"].exists)
        XCTAssertFalse(app.staticTexts["notice"].exists)
    }

    /// 作った直後に「送る」を押したら、その箱が送られる（「つくった」をまだ開いていなくても）
    func testNewestBoxIsTheOneToSend() {
        create("Alpha")
        app.terminate()
        app = launchApp()
        create("Bravo")
        shoot("newest")
        assertCurrentBox(is: "Bravo")
    }

    /// 途中の箱を消したあとも、見えている箱と「送る」の相手がずれない
    func testSendingAfterDeletingTheMiddleBox() {
        for title in ["Alpha", "Bravo", "Charlie"] { create(title) }
        app.swipeRight()
        assertCurrentBox(is: "Bravo")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH '「' AND label ENDSWITH '」のメニュー'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["箱を削除"].waitForExistence(timeout: 5))
        app.buttons["箱を削除"].tap()
        let confirm = app.buttons.matching(identifier: "削除").firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(app.descendants(matching: .any)["box-Bravo"].waitForNonExistence(timeout: 5))
        sleep(1)
        shoot("after-delete")
        assertCurrentBox(is: centeredBox(among: ["Alpha", "Charlie"]))
    }

    private func create(_ name: String) {
        app.buttons["箱を作る"].firstMatch.tap()
        let title = app.textFields["タイトル"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText(name)
        app.buttons["保存"].tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        sleep(1)
    }

    private func centeredBox(among names: [String]) -> String {
        let middle = app.frame.midX
        return names.first {
            let box = app.descendants(matching: .any)["box-\($0)"]
            return box.exists && box.frame.minX < middle && box.frame.maxX > middle
        } ?? "なし"
    }

    /// 真ん中に見えている箱と、「送る」で選ばれる箱が、どちらも `name` であること
    private func assertCurrentBox(is name: String) {
        XCTAssertEqual(centeredBox(among: ["Alpha", "Bravo", "Charlie"]), name, "見えている箱")
        app.buttons["送る"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["「\(name)」を送る"].waitForExistence(timeout: 5), "送る箱")
        app.buttons["閉じる"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["「\(name)」を送る"].waitForNonExistence(timeout: 5))
    }

    func testBoxWithPhoto() {
        app.buttons["箱を作る"].firstMatch.tap()
        let title = app.textFields["タイトル"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("Photo")
        app.buttons["入力を終える"].tap()
        app.descendants(matching: .any)["photo-picker"].firstMatch.tap()
        let photo = app.images.matching(NSPredicate(format: "identifier == 'PXGGridLayout-Info'")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 15))
        photo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["メインの写真を外す"].waitForExistence(timeout: 15))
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
