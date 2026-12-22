# おくりばこ Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 大切な日に開くメッセージ箱を作り、Firebase またはファイルで相手に届けられる iOS アプリを、12/23 中に記事と一緒に出せる状態にする。

**Architecture:** 端末内の `BoxStore`（@Observable、JSON + 写真ファイル）を中心に、届け方は `BoxDelivery` プロトコルの裏に置く。開封は「進行（`OpeningSequence`）」「箱の描画（RealityKit または 2.5D）」「手紙（`LetterView`）」に分け、描画だけを差し替えられるようにする。

**Tech Stack:** Swift 6.2（Swift 6 言語モード）/ SwiftUI / RealityKit / PhotosUI / ImageIO / Firebase iOS SDK / XcodeGen / Swift Testing

**Spec:** `docs/superpowers/specs/2026-12-22-okuribako-design.md`（見た目は `docs/design/ui-mocks.html` の案2、開封は `docs/design/open-animation.html`）

## Global Constraints

- iOS 26 以上。Xcode 26.0.1。Swift 6 言語モード（strict concurrency）。default actor isolation は `nonisolated` のまま、UI と Store に `@MainActor` を明示する
- 状態管理は `@Observable`。`ObservableObject` は使わない
- アプリの外部パッケージは Firebase iOS SDK のみ（FirebaseAuth, FirebaseFirestore）。Spark プラン、Cloud Storage は使わない
- Bundle ID と UTType は `com.mn329.okuribako`、URL scheme は `okuribako`
- 案1・案3 の要素（リスト行、グリッド、丸いバッジ、タップで跳ねて開く演出）は混ぜない。カードのタップは開封画面への移動だけに使う
- `GoogleService-Info.plist`、Team ID、個人の写真、メールアドレスをコミットしない
- plist が無くてもビルド・起動でき、ファイル経由で動く
- firebase コマンドには毎回 `--project <okuribako の ID>` を付ける。CLI のアカウントには別アプリ 別プロジェクト があり、誤ってルールを上書きしないため
- コミット末尾に `Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>`

## 設計書から変える点・補う点

| 項目 | 決定 | 理由 |
|---|---|---|
| 作る順番 | RealityKit と Firebase は並列。統合は RealityKit → Firebase の順 | ユーザー指定。時間切れのときの削る順番（設計書 5.10：先に 3D を 2.5D へ、Firebase は最後まで残す）は変えない |
| 送る・削除 | `contextMenu` をやめ、カード下のガラスの「…」メニューに置く | 開ける日前の長押し（揺れ）と衝突する |
| つくった箱 | 開ける日までは作った本人も開封画面を開けない | 一覧の挙動を 1 つにする |
| 重複判定 | 受け取った箱は必ず新しい `id` にし、`sourceID`（ファイル内の id）または `shareCode` で、受け取った箱どうしを比べる | 自分の箱を同じ端末で受け取り直せるようにする（完了条件 4） |
| ルール | `content` の作成時に、親の箱の持ち主も確認する | 設計書の案では、コードを知る他人が中身を書き込める |
| ルールの検証 | Firestore エミュレータで自動テストする（設計書 5.8 は手動のみ） | 「開ける日前に見られない」は失敗条件。Firebase の準備を待たずに確認できる |
| plist の取り込み | `optional: true` の参照ではなく、あるときだけコピーするビルドスクリプト | plist がある状態で生成した `.xcodeproj` をコミットすると、plist を持たない人のビルドが失敗する |
| 署名 | Automatic。Team は Xcode に登録済みの個人チーム。ID は gitignore した `Local.xcconfig` に置く | 確認はシミュレータのみだが、Xcode で実機を選んでもそのまま署名でき、再生成しても消えない |

## Review Focus

1. **長文 + 大きな写真**：Firestore の 1MiB を超えず送れる。超えるなら送信前に日本語で伝える → Task 6
2. **開封時にオフライン**：演出を始めず「通信できる場所で開いてください」を出し、箱は未開封のまま → Task 6
3. **コードの入力ゆれ**（小文字、ハイフンなし、前後の空白）：同じ箱を受け取れる。存在しないコードは理由を伝える → Task 6
4. **壊れたファイル、同じファイルの 2 度開き**：落ちず、一覧も壊れず、重複しない → Task 2
5. **別アプリの `GoogleService-Info.plist`**：Bundle ID が違えば Firebase を無効にして起動する（`~/Downloads` に実例あり）→ Task 6

## 並列の進め方

```
段階1（直列）  Task 1 土台 → Task 2 モデル・保存・共通の型
段階2（並列）  レーンA 画面      Task 3 → Task 4
               レーンB 開封      Task 5 → Task 7（RealityKit）
               レーンC Firebase  Task 6
               メイン            Task 8 の README と記事の初稿
段階3（直列）  Task 9 統合（A → B → C の順に merge）→ Task 8 の仕上げと公開
```

| レーン | 触ってよいファイル |
|---|---|
| A | `Services/ImageProcessor.swift`, `Views/`（`OpenBoxView` 以外）, `App/`, `ImageProcessorTests` |
| B | `Animation/`, `Views/OpenBoxView.swift`, `OpeningSequenceTests` |
| C | `Services/`（`ImageProcessor` 以外）, `Store/BoxStore.swift`, `firebase/`, `DeliveryTests` |
| メイン | `README.md`, `docs/`, `project.yml`, `Models/`, `Store/BoxPersistence.swift` |

- レーンごとにサブエージェント 1 つ、git worktree とブランチ（`lane/ui`, `lane/opening`, `lane/firebase`）1 つ。Task 2 のコミットから分ける
- 担当外のファイルや Task 2 で決めた型を変えたくなったら、自分では変えずメインに報告する
- `.xcodeproj` は各 worktree で `xcodegen generate` するが、レーンではコミットしない。統合時にメインが 1 回だけ作る
- 詰まった点は `docs/notes.md` に直接書かず、完了報告に含める
- シミュレータはレーンごとに用意する（`xcrun simctl create "Okuribako A" "iPhone 17"` など B・C も同様）。`TEST` の端末名を置き換え、`-derivedDataPath build` は worktree ごとに分かれる
- パッケージの取得は Task 1 で済ませ、全レーンが `-clonedSourcePackagesDirPath` で同じ取得先を使う（ディスク節約）。空きが 5GB を切ったら、並列をやめて終わったレーンの `build/` から消す
- 各レーンは `TEST` 成功で完了。メインが差分を確認してから統合する

## ファイル構成

```
project.yml / Config/Shared.xcconfig / Config/Local.xcconfig（gitignore）
Okuribako/App/        OkuribakoApp, RootView
Okuribako/Models/     Box（BoxColor, BoxOrigin 含む）, OkuribakoFile
Okuribako/Store/      BoxStore, BoxPersistence
Okuribako/Services/   ImageProcessor, ShareCode, BoxDelivery, FirestoreDelivery, FirebaseBootstrap
Okuribako/Views/      BoxCarouselView, BoxCardView, CreateBoxView, OpenBoxView, ReceiveView, SendBoxView
Okuribako/Animation/  OpeningSequence, LetterView, GiftBoxScene(RealityKit), GiftBox2DScene
OkuribakoTests/       BoxTests, OkuribakoFileTests, BoxStoreTests, ImageProcessorTests, OpeningSequenceTests, DeliveryTests
firebase/             firestore.rules, firebase.json, tests/
```

テストコマンド（以下 `TEST`）:
`xcodebuild test -project Okuribako.xcodeproj -scheme Okuribako -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath build -quiet`
成功 = 終了コード 0。`CODE_SIGNING_ALLOWED=NO` は付けない（Firebase Auth がキーチェーンを使うため）。

---

### Task 1: プロジェクトの土台

**Files:** Create `project.yml`, `Config/Shared.xcconfig`, `Okuribako/App/OkuribakoApp.swift`, `Okuribako/App/RootView.swift`, `Okuribako/Resources/Assets.xcassets`, `OkuribakoTests/BoxTests.swift`; Modify `.gitignore`

**Interfaces:** Produces: scheme `Okuribako`、target `Okuribako` / `OkuribakoTests`

- [ ] **Step 1:** `xcrun simctl list runtimes` に iOS 26 が、`xcrun simctl list devices` に「iPhone 17」が出ることを確認する（HANDOFF では導入済み）
- [ ] **Step 2:** `project.yml` を作る
  - `SWIFT_VERSION: 6.0`、deployment target `26.0`、iPhone のみ、縦向きのみ、`CODE_SIGN_STYLE: Automatic`、`OTHER_LDFLAGS: $(inherited) -ObjC`
  - パッケージ `https://github.com/firebase/firebase-ios-sdk` を `exactVersion: 12.6.0` で固定（Xcode 26.0.1 で解決・ビルドできなければ 12.4.0）
  - Info.plist：表示名「おくりばこ」、`NSAllowsLocalNetworking`（エミュレータ用）、URL scheme、exported UTType（`public.json` に準拠、拡張子 `okuribako`）、Document Types、`LSSupportsOpeningDocumentsInPlace: false`
  - post-build script：`${SRCROOT}/GoogleService-Info.plist` があるときだけバンドルにコピーする（`ENABLE_USER_SCRIPT_SANDBOXING: NO`）
- [ ] **Step 3:** `Shared.xcconfig` に `#include? "Local.xcconfig"` を書き、`Config/Local.xcconfig` と `node_modules/` を `.gitignore` に加える。`Local.xcconfig` には `DEVELOPMENT_TEAM = <ID>` を書く（ID は `defaults read com.apple.dt.Xcode IDEProvisioningTeamByIdentifier` の個人チームの `teamID`）
- [ ] **Step 4:** `RootView` は `TabView` に `Tab("とどいた", systemImage: "tray.and.arrow.down.fill")` と `Tab("つくった", systemImage: "paperplane.fill")` を置く。`.preferredColorScheme(.dark)`
- [ ] **Step 5:** `xcodegen generate` → plist が無い状態で `TEST` → 成功。シミュレータで起動し、タブ 2 つをスクリーンショットで確認
- [ ] **Step 6:** Commit `chore: scaffold Xcode project`

### Task 2: モデル・保存・ファイル形式・共通の型

**Files:** Create `Models/Box.swift`, `Models/OkuribakoFile.swift`, `Store/BoxPersistence.swift`, `Store/BoxStore.swift`、並列用の仮実装（下記）; Test `BoxTests.swift`, `OkuribakoFileTests.swift`, `BoxStoreTests.swift`

**Interfaces — Produces:**
```swift
// Box は設計書 5.2 の定義に sourceID: UUID? を加える
extension Box {
  func canOpen(now: Date) -> Bool                               // now >= openDate
  func remainingDays(now: Date, calendar: Calendar) -> Int      // 下限 0
}
struct BoxContent: Sendable, Equatable { var message: String; var photoJPEG: Data? }
struct OkuribakoFile: Codable, Sendable {
  static let currentSchemaVersion = 1
  init(box: Box, photoJPEG: Data?)
  func encoded() throws -> Data
  static func decode(_ data: Data) throws -> OkuribakoFile      // OkuribakoFileError.unreadable / .unsupportedVersion
}
struct BoxPersistence: Sendable {
  init(directory: URL)
  func load() throws -> [Box]; func save(_ boxes: [Box]) throws
  func writePhoto(_ photo: ProcessedPhoto, id: UUID) throws -> (photo: String, thumb: String)
  func photoURL(_ fileName: String) -> URL; func deletePhotos(of box: Box) throws
}
struct ProcessedPhoto: Sendable { var full: Data; var thumb: Data }
@MainActor @Observable final class BoxStore {
  init(persistence: BoxPersistence, defaults: UserDefaults, now: @escaping () -> Date,
       processPhoto: @escaping @Sendable (Data) async throws -> ProcessedPhoto = ImageProcessor.process,
       delivery: (any BoxDelivery)? = nil)
  private(set) var boxes: [Box]
  func seedIfNeeded()
  func add(_ box: Box, photo: ProcessedPhoto?) throws
  func delete(_ box: Box) throws
  func markOpened(_ box: Box) throws
  enum ImportResult: Equatable { case added(UUID), duplicate(UUID) }
  func importFile(_ data: Data) async throws -> ImportResult
  func exportFile(_ box: Box) throws -> Data
  func photoURL(for box: Box, thumbnail: Bool) -> URL?
  var canDeliverByCode: Bool { get }                            // delivery != nil
  func send(_ box: Box) async throws -> String                  // 送信済みなら同じコードを返す
  func receive(code: String) async throws -> ImportResult
  func prepareForOpening(_ box: Box) async throws -> Box        // 未取得なら中身を取得して保存
}
```

**並列用の仮実装**（各レーンが中身を置き換える。宣言は各 Task の Interfaces のとおり）
- `ImageProcessor.process`（→A）は `.unreadable` を投げる
- `BoxDelivery` / `DeliveryError` / `ShareCode` / `FirebaseBootstrap`（→C）。`normalize` は大文字化とハイフン除去のみ、`start()` は `nil`
- `BoxStore.send` / `receive`（→C）は `DeliveryError.unavailable` を投げる。`prepareForOpening`（→C）は取得済みの箱をそのまま返す
- `BoxColor.base` / `meshColors` は値まで決める（モックの hex）。A と B の両方が使うため `Models/Box.swift` に置く
- `OpenBoxView(box: Box)`（→B）は閉じるボタンだけの画面

- [ ] **Step 1: 失敗するテストを書く**（時計は注入、保存先はテストごとの一時フォルダ）
```swift
// 開ける日 = 2026-12-25T00:00+09:00、カレンダーは Asia/Tokyo
#expect(box.canOpen(now: openDate) == true)
#expect(box.canOpen(now: openDate.addingTimeInterval(-1)) == false)
#expect(box.remainingDays(now: /* 12/22 23:59 */, calendar: tokyo) == 3)
#expect(box.remainingDays(now: /* 12/24 23:59 */, calendar: tokyo) == 1)
#expect(box.remainingDays(now: /* 12/26 */, calendar: tokyo) == 0)
// ファイル: title, message, openDate, color, 写真が往復で一致
#expect(throws: OkuribakoFileError.unreadable) { try OkuribakoFile.decode(Data("{".utf8)) }
#expect(throws: OkuribakoFileError.unsupportedVersion) { try OkuribakoFile.decode(schemaVersion2JSON) }
// Store
//  seedIfNeeded を 2 回 → boxes.count == 2、タイトルは「サンプルの箱」「3日後のおたのしみ」
//  add → 同じフォルダで BoxStore を作り直す → 同じ箱が読める
//  delete → 写真 2 ファイルも消える
//  自分が作った箱のファイルを importFile → .added（origin == .received、id は別）
//  同じファイルをもう一度 → .duplicate、boxes.count は不変
//  壊れたデータ → throw し、boxes は不変
//  boxes.json が壊れている → 空で起動し、元ファイルは boxes.corrupt.json として残る
```
- [ ] **Step 2:** `TEST` → 失敗（型が無い）を確認
- [ ] **Step 3:** 上の宣言どおりに実装する。JSON は ISO8601、書き込みは `.atomic`。シードの文面と色は設計書 5.2 のとおり
- [ ] **Step 4:** `TEST` → 成功
- [ ] **Step 5:** Commit `feat: add box model, persistence and shared interfaces`。ここから 3 レーンに分ける

### Task 3: 画像最適化（レーンA）

**Files:** Create `Services/ImageProcessor.swift`; Test `ImageProcessorTests.swift`

**Interfaces — Produces:** `enum ImageProcessor { static let maxFullBytes = 500_000; @concurrent static func process(_ data: Data) async throws -> ProcessedPhoto }`（読めないデータは `ImageProcessorError.unreadable`）

- [ ] **Step 1: 失敗するテストを書く**。入力はテスト内で生成した 4000×3000 のノイズ画像（GPS と Orientation=6 を付与）
```swift
#expect(max(full.width, full.height) <= 1600)
#expect(max(thumb.width, thumb.height) <= 400)
#expect(full.height > full.width)                       // 向きが補正されている
#expect(properties(full)[kCGImagePropertyGPSDictionary] == nil)
#expect(result.full.count <= ImageProcessor.maxFullBytes)
await #expect(throws: ImageProcessorError.unreadable) { try await ImageProcessor.process(Data([0])) }
```
- [ ] **Step 2:** `TEST` → 失敗を確認
- [ ] **Step 3:** 実装する。品質 0.8 → 0.7 → 0.6、まだ 500KB を超えるなら長辺を 1280 → 1024 → 800 と下げる。元と結果のサイズ・解像度を `Logger(category: "image")` に出す
- [ ] **Step 4:** `TEST` → 成功
- [ ] **Step 5:** Commit `feat: add photo optimization`

### Task 4: 一覧・作成・送受信の画面（レーンA）

**Files:** Create `Views/BoxCarouselView.swift`, `Views/BoxCardView.swift`, `Views/CreateBoxView.swift`, `Views/SendBoxView.swift`, `Views/ReceiveView.swift`; Modify `App/RootView.swift`, `App/OkuribakoApp.swift`

**Interfaces:**
- Consumes: `BoxStore`, `ImageProcessor.process`, `ShareCode`, `OpenBoxView(box:)`, `BoxColor.meshColors`
- Produces: `BoxCarouselView(origin: BoxOrigin)`, `BoxCardView(title: String, color: BoxColor, openDate: Date, label: String)`

- [ ] **Step 1:** `BoxCardView`：角丸 34、`MeshGradient`（色はモックの `.m-red`〜`.m-purple` の hex）、リボン帯、`gift.fill`、New York のタイトル、大きな残り日数。「視差効果を減らす」では動かさない
- [ ] **Step 2:** `BoxCarouselView`：背景 #0d0d10、見出し「おくりばこ」、サブ「とどいた箱 n つ・左右にスワイプ」（つくったタブは「つくった箱 n つ・左右にスワイプ」）、`.viewAligned` の横スクロール、`.scrollTransition` で縮小・薄く、ページの点
  - 開ける日前：タップか長押しで揺れ、`.warning` の触覚、日数が「M月d日に開けられます」に変わり 3 秒で戻る
  - 開ける日以降：「タップして開ける」。タップで開封画面（`fullScreenCover`）へ
  - カード下にガラスの「…」メニュー（送る＝つくった箱のみ、削除＝確認あり）。空なら `ContentUnavailableView`「まだ箱がありません」
- [ ] **Step 3:** `CreateBoxView`：設計書 5.1 のフォームとライブプレビュー。タイトルは空白だけでは保存不可で 40 字まで、本文は 2,000 字まで、日付は今日以降を `startOfDay` にする。写真の読み込み中は ✓ を無効、失敗したらアラート。保存後は「つくった」タブへ移る
- [ ] **Step 4:** ファイルの受け渡し：`SendBoxView` に `ShareLink`（`FileRepresentation`）と注意書き「ファイルには中身が含まれます。開ける日より前に見られる可能性があります」。`ReceiveView` に「ファイルから」（`fileImporter`）。`onOpenURL` でもファイルを受ける（security-scoped access）。結果は「箱がとどきました」「この箱はもう受け取っています」「このファイルは開けませんでした」
- [ ] **Step 5:** コードの受け渡し：`SendBoxView` は「コードで送る」を主、ファイルを補助にし、送る前に「メッセージと写真がサーバー（Firebase）に保存されます」と示す。文面は設計書 5.4 の例と `okuribako://receive/{code}`。`ReceiveView` にコード入力、`onOpenURL` に URL。`DeliveryError` ごとに日本語の理由を出す。`canDeliverByCode == false` ならコードの項目を出さない
- [ ] **Step 6:** `TEST` → 成功。シミュレータで次を確認する：シード 2 箱が見える／3 日後の箱が揺れて日付が出る／写真付きの箱を作ると「つくった」に出る／再起動しても残る／書き出したファイルを `xcrun simctl openurl <端末> file://…` で受け取れ、2 度目は重複になる。スクリーンショットをモック案2と見比べる
- [ ] **Step 7:** Commit `feat: add carousel, create, send and receive screens`

### Task 5: 開封の流れ（レーンB）

**Files:** Create `Animation/OpeningSequence.swift`, `Animation/LetterView.swift`, `Animation/GiftBox2DScene.swift`; Test `OpeningSequenceTests.swift`; Modify `Views/OpenBoxView.swift`

**Interfaces:** Consumes: `BoxStore.prepareForOpening`, `markOpened`, `photoURL`, `BoxColor.base`。Produces:
```swift
enum OpeningPhase: Int, Comparable, Sendable { case idle, charging, untie, slip, lift, hinge, rise, read }
@MainActor @Observable final class OpeningSequence {
  static let holdDuration: TimeInterval = 1.2
  private(set) var phase: OpeningPhase; private(set) var holdProgress: Double   // 0...1
  // 1.2 秒の長押しは開封画面の中で行う。VoiceOver には一度で開ける accessibilityAction を付ける
  func press(at: TimeInterval); func release(); func tick(at: TimeInterval)     // 描画ループから呼ぶ
}
struct GiftBox2DScene: View { init(color: BoxColor, phase: OpeningPhase, holdProgress: Double) }  // Task 7 の GiftBoxScene も同じ init
struct LetterView: View { init(box: Box, photoURL: URL?, revealed: Bool) }
```

- [ ] **Step 1: 失敗するテストを書く**
```swift
// press(at: 0) → tick(0.6): .charging、holdProgress ≈ 0.5
// release() → .idle、holdProgress == 0。その後 tick(5) でも .idle のまま
// press(at: 10) → tick(11.2): .untie。以後 release() しても戻らない
// 完了からの経過: 0.45 .slip / 0.95 .lift / 1.21 .hinge / 1.86 .rise / 3.66 .read
```
- [ ] **Step 2:** `TEST` → 失敗を確認 → `OpeningSequence` を実装 → 成功
- [ ] **Step 3:** `GiftBox2DScene` は簡素な版（箱、ふた、リボンを `rotation3DEffect` で動かす）。3D が間に合わないときの土台になる
- [ ] **Step 4:** `OpenBoxView` と `LetterView`：床の光の輪、25/50/75% の `.impact(.light)`、ほどけで `.impact(.medium)`、ふたで `.success`。手紙は 1.8 秒で飛び出し、位置・大きさ・傾きを試作の flyY / flyS / flyR と同じカーブで別々に動かす（オーバーシュートなし）。背景は #f4efe6、紙は #fffdf8、本文は 1 行ずつ現れる。長い本文はスクロールできる。`.read` で `markOpened`。「視差効果を減らす」ではクロスフェード。2 回目以降は `.lift` から始める。表示時に `prepareForOpening` を呼び、終わるまで長押しを受け付けず、失敗したら理由と「もう一度」を出す
- [ ] **Step 5:** `TEST` → 成功。シミュレータで、サンプルの箱の開封と、途中で離すと戻ることを確認（一覧はレーンA の担当なので、`OpenBoxView` の `#Preview` か、コミットしない一時的な起動画面で見る）
- [ ] **Step 6:** Commit `feat: add opening flow`

### Task 6: Firebase で届ける（レーンC）

**Files:** Create `firebase/firestore.rules`, `firebase/firebase.json`, `firebase/tests/rules.test.mjs`, `firebase/tests/package.json`, `Services/FirestoreDelivery.swift`; Test `DeliveryTests.swift`; Modify `Services/ShareCode.swift`, `Services/BoxDelivery.swift`, `Services/FirebaseBootstrap.swift`, `Store/BoxStore.swift`

**Interfaces — Produces:**
```swift
enum ShareCode {
  static let alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"   // 32 文字。I O 0 1 を除く
  static func generate() -> String                            // "K7QM3XPA"（保存形）
  static func normalize(_ input: String) -> String?           // 不正なら nil
  static func display(_ code: String) -> String               // "K7QM-3XPA"
}
protocol BoxDelivery: Sendable {                              // 設計書 5.4 に delete を追加
  func send(_ box: Box, content: BoxContent) async throws -> String
  func receive(code: String) async throws -> Box
  func fetchContent(for box: Box) async throws -> BoxContent
  func delete(code: String) async throws
}
enum DeliveryError: Error, Equatable { case unavailable, notFound, notYetOpen, offline, tooLarge, notOwner }
enum FirebaseBootstrap { static func isUsable(plist: [String: Any]?, bundleID: String) -> Bool; @MainActor static func start() -> (any BoxDelivery)? }
```

- [ ] **Step 1: ルールのテストを書く**（`@firebase/rules-unit-testing`、project は `demo-okuribako`）
  - 未ログインは読めない／`boxes` の list は拒否／他人の `ownerUid` での作成は拒否
  - 受け取り側：`openAt` が未来なら `content/main` は拒否、過去なら許可。持ち主は未来でも読める
  - 他人の箱の下への `content` 作成は拒否。箱と中身を 1 つの batch で作れる
  - 既存の箱の update は持ち主でも拒否（`openAt` を早められない）。delete は持ち主だけ
- [ ] **Step 2:** `cd firebase && firebase emulators:exec --only firestore --project demo-okuribako 'npm --prefix tests test'` → 失敗を確認
- [ ] **Step 3:** 設計書 5.4 のルールを次のとおり直して書き、Step 2 のコマンドが成功することを確認
  - 箱の create に `request.resource.data.openAt is timestamp` を加える
  - `content` は `main` だけを許可し、create に `getAfter(/databases/$(database)/documents/boxes/$(code)).data.ownerUid == request.auth.uid` を加える
- [ ] **Step 4: Swift の失敗するテストを書く**（通信は `FakeDelivery`）
```swift
#expect(ShareCode.normalize(" k7qm-3xpa ") == "K7QM3XPA")
#expect(ShareCode.normalize("k7qm3xpa") == "K7QM3XPA")
#expect(ShareCode.normalize("K7QM-3XP0") == nil); #expect(ShareCode.normalize("K7QM") == nil)
#expect(FirebaseBootstrap.isUsable(plist: ["BUNDLE_ID": "com.example.other"], bundleID: "com.mn329.okuribako") == false)
#expect(FirebaseBootstrap.isUsable(plist: nil, bundleID: "com.mn329.okuribako") == false)
// receive → isContentFetched == false かつ message が空。同じコードの 2 回目は .duplicate
// prepareForOpening が .offline → throw、openedAt == nil、isContentFetched == false
// prepareForOpening 成功 → 本文・写真・サムネイルが保存され、再取得しない
// 本文 2,000 字 + 写真 500,000 バイト → FirestoreDelivery.payloadSize(...) < 1_000_000
// 送信済みの箱を delete → delivery.delete(code:) が呼ばれる。失敗したら端末側も残し、エラーを返す
```
- [ ] **Step 5:** `TEST` → 失敗を確認 → 実装 → 成功。`FirestoreDelivery` の方針：
  - 各操作の前に匿名サインインの完了を待つ。箱と中身は 1 つの batch で書き、消すときも両方を消す。既にあるコードなら作り直す
  - 読み取りは `source: .server`（キャッシュで成功扱いにしない）。書き込みと読み取りは 15 秒で `.offline`。送信前に `NWPathMonitor` で接続を確かめ、オフラインの書き込みが後から勝手に送られるのを防ぐ
  - `payloadSize` が 1,000,000 バイト以上なら `.tooLarge`
- [ ] **Step 6:** `FirebaseBootstrap.start()` に DEBUG 限定の起動引数 `-useFirebaseEmulator` を付ける（`FirebaseOptions` をコードで作り、Auth / Firestore エミュレータに接続）。エミュレータに対して送る → 受け取る → 開ける日前の `fetchContent` が `.notYetOpen` になることを、引数があるときだけ動く結合テストで確認（送り手と受け手は別の匿名 ID にする）
- [ ] **Step 7:** Commit `feat: deliver boxes via Firebase`

### Task 7: RealityKit の開封（レーンB）

**Files:** Create `Animation/GiftBoxScene.swift`; Modify `Views/OpenBoxView.swift`

**Interfaces:** Consumes: `OpeningPhase`, `GiftBox2DScene`。Produces: `struct GiftBoxScene: View { init(color: BoxColor, phase: OpeningPhase, holdProgress: Double) }`

- [ ] **Step 1: 見極め**：箱、ふた、リボン帯、`DirectionalLight`、`PerspectiveCamera` だけを `RealityView` に出し、シミュレータのスクリーンショットを撮る。立体に見えない、または描画できず、2 回直しても改善しなければ Step 4 へ
- [ ] **Step 2:** 設計書 5.5 の部品を加える：奥の辺を軸にした親 Entity でふたを 118° 開く、押し出しの蝶結び、箱の中の `PointLight`、光の柱、`ParticleEmitterComponent` の金の粒、ためる間の震え（進み具合の 2 乗に比例）
- [ ] **Step 3:** `phase` の変化に合わせて動かし、`OpenBoxView` の描画を `GiftBoxScene` に替える。録画して試作と見比べる：途中で止まらない、箱と手紙の出る位置が合う、5 色とも見える
- [ ] **Step 4（見送る場合だけ）:** `GiftBox2DScene` を試作と同じ見た目（6 面の箱、粒子、光の柱）まで仕上げ、理由を `docs/notes.md` に書く
- [ ] **Step 5:** `TEST` → 成功。Commit `feat: add 3D opening animation`

### Task 8: 記事・README・公開（メイン。Step 2 と 4 の初稿は段階2、残りは Task 9 の後）

**Files:** Create `docs/advent-article.md`, `docs/notes.md`, `docs/release.md`, `README.md`; Modify `docs/HANDOFF.md`

- [ ] **Step 1:** `docs/notes.md`：実際に詰まった点、判断、画像の実測値（Task 3 のログ）。各タスクの途中でも書き足す
- [ ] **Step 2:** 記事の下書き：設計書 5.9 の構成、2,000〜3,000 字、`【スクリーンショット：…】` の差し込み位置。**段階2 の間に初稿を書き**、「詰まったところ」と、3D・Firebase の書き方は統合後の事実で直してから渡す。Qiita への投稿はユーザーが 12/23 中に行う
- [ ] **Step 3:** 記事用に、一覧・作成・開封・手紙のスクリーンショットをシミュレータで撮り、`docs/screenshots/` に置く（サンプルデータのみ。個人の写真や実名は使わない）
- [ ] **Step 4:** `README.md`（開発手順、plist の置き方、ルールのデプロイ、Xcode での Team の選び方）と `docs/release.md`（Bundle ID 案、App Store 説明文案、プライバシーポリシー案。匿名 ID を失うと送った箱を消せないことを書く）
- [ ] **Step 5:** 記事に、作っていない機能・個人名・相手が分かる情報が無いか読み直す
- [ ] **Step 6:** 完了条件 1〜4 を最初から通しで確認し、`TEST` とルールのテストも成功させる
- [ ] **Step 7:** `git log -p --all | grep -nE 'AIza|DEVELOPMENT_TEAM = [A-Z0-9]{10}'` が空であることを確かめて Commit。その後 `gh repo create mn329/okuribako --public --source . --push`

### Task 9: 統合（メイン）

**Files:** Modify `App/OkuribakoApp.swift`、生成した `Okuribako.xcodeproj`

- [ ] **Step 1:** `lane/ui` → `lane/opening` → `lane/firebase` の順に main へ merge。1 つごとに `xcodegen generate` と `TEST` → 成功
- [ ] **Step 2:** `OkuribakoApp` で `FirebaseBootstrap.start()` の結果を `BoxStore` の `delivery` に渡す（テスト実行中は呼ばない）。`TEST` と、plist なしでの起動を確認
- [ ] **Step 3:** `-useFirebaseEmulator` を付けたシミュレータ 2 台で、箱を作る → コードで送る → 受け取る → 開ける日前は開けない → 今日の箱は写真付きで開封できる、を通しで確認。通信を切ったときの表示も見る
- [ ] **Step 4:** Commit し、worktree と各レーンの `build/` を片付ける
- [ ] **Step 5: 本番につなぐ**（下の「Firebase の準備」が済み次第）：新しい plist の `BUNDLE_ID` が `com.mn329.okuribako` であることを確かめてリポジトリ直下に置き、`firebase deploy --only firestore:rules --project <ID>`。エミュレータなしで Step 3 と同じ確認をする。`git status` に plist が出ないこと

---

## Firebase の準備（Task 9 の Step 5 に必要）

`~/Downloads/GoogleService-Info.plist` は別アプリ（`com.example.other`）のもので、使えない。

1. Firebase プロジェクトを新規作成（Spark のまま）
2. iOS アプリ `com.mn329.okuribako` を登録し、plist を取得
3. Firestore を `asia-northeast1`（東京）に作成
4. Authentication で「匿名」を有効化

1〜3 はログイン済みの Firebase CLI で Claude が代行できる見込み（ユーザーのアカウントに作るため、許可が必要）。4 はコンソールでの操作を想定。
