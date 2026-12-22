# おくりばこ 設計書

- 日付: 2026-12-22
- 状態: **承認済み（2026-12-22）**
- 参照モック: `docs/design/ui-mocks.html`（案2 カルーセル）, `docs/design/open-animation.html`（開封アニメーション）

## 1. 目的と背景

大切な日に開くメッセージ箱を作って、相手に届けられる iOS アプリ。クリスマスプレゼントに添える「+アルファ」が出発点だが、誕生日・記念日にも使える汎用形にする。

- Dotlog アドベントカレンダー 12/23 の記事のネタであり、**12/23 中に記事を公開し、アプリも動く状態にする**のが最優先。
- 紙のカードは渡した瞬間に読めるが、アプリなら「開ける日まで開かない」演出ができる、という価値が中心。
- Flutter ではなく SwiftUI を選んだのは、プレゼントに添えるアプリとして iOS らしい質感と滑らかさを優先したため。

### 成功の基準（完了条件）

1. Xcode でビルドが通り、iOS シミュレータで起動できる
2. サンプルの箱が開封できる
3. 箱を作って保存し、一覧に表示される
4. 箱を届けて受け取り直せる（ファイル経由は必須。Firebase 経由は `GoogleService-Info.plist` が用意されれば確認する）
5. `docs/advent-article.md` に Qiita へ貼れる記事が完成している
6. GitHub の public リポジトリ `okuribako` に push 済み

## 2. ゴール / 非ゴール / アンチゴール

**ゴール**
- 3 画面（箱一覧・箱を作る・開封）を、記事のスクリーンショットに耐える見た目で仕上げる
- 開封体験をリッチにする（リボンがほどけ、ふたが開き、メッセージが手前に飛び出す）
- Firebase 経由で相手のアプリに箱を届けられる
- 写真は最適化（長辺 1600px・JPEG 品質 0.8・EXIF 除去）し、サムネイル（長辺 400px）も作る

**非ゴール（今回やらない）**
- アカウント登録・ログイン画面（匿名認証のみ）
- 通知（プッシュ・ローカルとも）、Cloud Functions
- 課金
- Android / Web
- Universal Links（独自ドメインが必要なため。v2 以降）

**アンチゴール（技術的に動いても失敗とみなすもの）**
- 開ける日より前に、受け取った人が中身（メッセージ・写真）を見られてしまう
- 写真の位置情報（EXIF/GPS）が外部に出る
- 秘密情報（`GoogleService-Info.plist`、証明書、個人の写真）がリポジトリに入る
- 実装していない機能を記事で「作った」と書く

## 3. 制約

- Swift 6.2 / Xcode 26.0.1、**Swift 6 言語モード**（strict concurrency）
- **iOS 26 以上**（Liquid Glass を条件分岐なしで使う）。受け取る側も iOS 26 以上が必要
- 状態管理は Observation（`@Observable`）。`ObservableObject` は使わない
- 外部パッケージは **Firebase iOS SDK のみ**（FirebaseAuth, FirebaseFirestore）。それ以外は標準フレームワーク（SwiftUI / RealityKit / PhotosUI / ImageIO / UniformTypeIdentifiers）
- Firebase は **Spark（無料）プラン**で動く構成にする → Cloud Storage は使わない（Blaze 必須のため）
- 端末内の保存はファイル（Application Support）。写真はアプリ内にコピーして保持
- ディスク空き容量が少ない（7.1GB）。シミュレータランタイム（8GB）と Firebase SDK の取得に空きが必要

## 4. 検討したアプローチ

### 4.1 UI の方向性（ユーザーが選択）
| 案 | 内容 | 結果 |
|---|---|---|
| 1 リスト | 純正アプリ風のリスト、行からズームで開封 | 不採用 |
| **2 カルーセル** | 大きなカードを 1 つずつ横スワイプ、長押しで開封、New York 書体の手紙 | **採用**（リッチさを優先） |
| 3 コレクション | 丸いバッジのグリッド、タップで跳ねて開く | 不採用 |

選ばれなかった案の要素（グリッド、丸いバッジ、タップ開封、リスト行）は混ぜない。

### 4.2 開封の操作（ユーザーが選択）
- **長押し（採用）** / リボンを指で引っぱる（不採用：工数増）

### 4.3 届け方（ユーザーが選択）
| 案 | トレードオフ | 結果 |
|---|---|---|
| ファイル（.okuribako）のみ | サーバー不要・プライバシー最強。ただし直接は届かず、ファイルを解析すれば中身を先に見られる | 補助手段として残す |
| **Firebase（Auth 匿名 + Firestore）** | 直接届く。開ける日までサーバー側で中身を渡さない制御ができる。外部送信が発生しプライバシー対応が増える | **採用** |
| CloudKit | 自前サーバー不要・Apple ID のみ。Apple 限定、共有 UX が重い | 不採用 |

### 4.4 写真の置き場所（こちらの判断）
| 案 | トレードオフ | 結果 |
|---|---|---|
| **Firestore のドキュメントに Base64 で同梱** | Spark で動く。1 ドキュメント 1MiB 上限 → 最適化後 ~500KB（Base64 で ~670KB）なら収まる | **採用**（上限超過時は品質を段階的に下げて再圧縮） |
| Cloud Storage | 画像管理に本来向く。Blaze（従量課金・カード登録）が必須 | v2 で移行できるよう抽象化しておく |

## 5. 決まった設計

### 5.1 画面構成

```
TabView（Liquid Glass のタブバー）
├─ とどいた（受け取った箱）  ─┐
└─ つくった（作った箱）       ─┴─ BoxCarouselView（同じ画面をフィルタして使う）
     toolbar: 左「受け取る」（コード入力 / ファイル）, 右「＋」（箱を作る）
       ├─ .sheet → CreateBoxView
       └─ .fullScreenCover → OpenBoxView
```

**箱一覧（BoxCarouselView）** — モック案2の左画面
- 黒背景、大見出し「おくりばこ」、サブ「とどいた箱 n つ・左右にスワイプ」
- 横ページングの大きなカード（`ScrollView(.horizontal)` + `.scrollTargetBehavior(.viewAligned)` + `.scrollTransition` で左右のカードを縮小・薄く）
- カード：箱の色の MeshGradient（ゆっくり動く）、リボン帯、`gift.fill`、タイトル（New York）、残り日数を大きく
- 開ける日前：残り「n 日」。タップ／長押しするとカードが揺れ（keyframeAnimator）、`.sensoryFeedback(.warning)`、日数表示が「M月d日に開けられます」に切り替わる（`.contentTransition(.numericText())` / 数秒で戻る）
- 開ける日以降：カードに「タップして開ける」。**タップで開封画面（fullScreenCover）へ移り、開封画面の中で箱を長押し（1.2 秒）して開ける**（5.5）
- 空の状態：`ContentUnavailableView`（「まだ箱がありません」＋作る／受け取るボタン）
- つくった箱のカードには「送る」導線（カードの contextMenu と、カード下の小さなガラスボタン）

**箱を作る（CreateBoxView）** — モック案2の中央画面
- `.sheet`（ダーク）。toolbar：✕（`.cancellationAction`）、✓（`.confirmationAction`、タイトル必須）
- 上部に完成形カードのライブプレビュー（入力に合わせて色・タイトル・残り日数が変わる）
- Form：タイトル（TextField）、メッセージ（TextEditor）、写真（PhotosPicker、選択後はサムネイル表示と削除）、開ける日（DatePicker `.compact`、今日以降）、箱の色（赤・青・緑・金・紫）
- 保存すると端末に保存して一覧へ戻る（「つくった」タブ）。この時点ではアップロードしない

**開封（OpenBoxView）** — `docs/design/open-animation.html`
- 5.5 のアニメーション後、生成りの紙に手紙を表示（写真 → 日付 → タイトル（New York）→ 本文）
- 写真なしは、箱の色のグラデーション＋`gift.fill`
- toolbar：✕ 閉じる、共有（つくった箱のみ。届ける操作は 5.4）
- 2 回目以降は短縮版の演出（ふたが開く → 手紙）にするかは builder 判断

### 5.2 データモデル

```swift
enum BoxColor: String, Codable, CaseIterable, Sendable { case red, blue, green, gold, purple }
enum BoxOrigin: String, Codable, Sendable { case created, received }

struct Box: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var title: String
    var message: String          // 受け取った箱で未取得なら空（5.4）
    var openDate: Date           // 送り主の端末で「その日の 0:00」
    var color: BoxColor
    var origin: BoxOrigin
    var photoFileName: String?   // Application Support/Photos/<id>.jpg
    var thumbFileName: String?   // Application Support/Photos/<id>_thumb.jpg
    var createdAt: Date
    var openedAt: Date?
    var shareCode: String?       // Firebase に送った／受け取ったときのコード
    var isContentFetched: Bool   // 受け取った箱で中身を取得済みか
}
```

- **`openDate` の意味（判断：こちら）**：送り主のタイムゾーンでの「開ける日 0:00」を表す**絶対時刻**（`Date`）。作成時に `Calendar.current.startOfDay(for: 選んだ日)` で決め、以後どの端末でもこの時刻を使う。Firestore の `openAt` も同じ値
- 開けられる判定：`now >= openDate`（サーバールールの `request.time >= openAt` と一致させる）
- 残り日数：受け取り側のカレンダーで `dateComponents([.day], from: startOfDay(now), to: startOfDay(openDate)).day`。表示用の「M月d日」も受け取り側のタイムゾーンで表示（時差がある場合に日付表示が 1 日ずれ得ることは許容し、notes に記録）
- **BoxStore**（`@MainActor @Observable final class`）：`boxes`、`add`、`delete`、`markOpened`、`importFile`、`receive(code:)`、`send(box:)`。`@Environment` で注入、画面は `@Bindable` / 直接参照
- 永続化：`Application Support/boxes.json`（`JSONEncoder`、ISO8601）。写真は別ファイル
- 初回起動シード（`UserDefaults` の `didSeed` フラグ）：
  - 「サンプルの箱」（origin: received、openDate: 今日、メッセージ「開けてくれてありがとう。大切な日に、こんなふうにメッセージが届きます。」、写真なし、赤）
  - 「3日後のおたのしみ」（origin: received、openDate: 今日+3日、写真なし、緑）※スクショ用

### 5.3 画像最適化（ImageProcessor）
- `PhotosPicker` → `loadTransferable(type: Data.self)` で元データ取得（`nonisolated` / バックグラウンドで処理）
- ImageIO：`CGImageSourceCreateThumbnailAtIndex`（`kCGImageSourceThumbnailMaxPixelSize` 1600 / 400、`kCGImageSourceCreateThumbnailWithTransform: true` で向き補正）
- `CGImageDestination` で JPEG（品質 0.8）。メタデータは書き込まない（EXIF/GPS 除去）。`kCGImageDestinationOptimizeColorForSharing`
- 本画像が 500KB を超えたら品質を 0.7 → 0.6 と下げて再圧縮（Firestore 1MiB 上限への安全策）
- `Logger(subsystem:category:"image")` で「元サイズ・元解像度 → 本画像サイズ・サムネイルサイズ」を出力。実測値は `docs/notes.md` に記録

### 5.4 届ける／受け取る

**Firebase 経由（主）**
- 起動時 `FirebaseApp.configure()` → `Auth.auth().signInAnonymously()`
- `GoogleService-Info.plist` が無い場合は Firebase 機能を無効化し、ファイル経由だけで動く（ビルド・起動は可能）
- Firestore 構造：
  - `boxes/{code}`：`title, color, openAt (Timestamp), ownerUid, createdAt, schemaVersion`
  - `boxes/{code}/content/main`：`message, photoBase64?, ownerUid`
- `code`：紛らわしい文字を除いた 32 文字種 × 8 桁のランダム（例 `K7QM-3XPA`）。衝突時は再生成
- 送る：つくった箱の「送る」→ アップロード → コードと `okuribako://receive/{code}` を共有シート（`ShareLink`）で送る文面を作る
  - 文面例：「おくりばこが届きました🎁 アプリの『受け取る』でコード K7QM-3XPA を入力してください」
- 受け取る：toolbar「受け取る」→ コード入力、または `okuribako://receive/{code}` を開く（`onOpenURL`）→ `boxes/{code}` を取得し、とどいた箱として保存（中身はまだ取得しない）
- 開ける日以降の開封時に `content/main` を取得してローカル保存（写真はサムネイルを端末で生成）。オフラインなら「通信できる場所で開いてください」
- **セキュリティルール（中身を開ける日まで渡さない）**
  ```
  match /boxes/{code} {
    allow get: if request.auth != null;
    allow list: if false;
    allow create: if request.auth != null && request.resource.data.ownerUid == request.auth.uid;
    allow delete: if request.auth != null && resource.data.ownerUid == request.auth.uid;
    match /content/{doc} {
      allow get: if request.auth != null &&
        (get(/databases/$(database)/documents/boxes/$(code)).data.ownerUid == request.auth.uid
         || request.time >= get(/databases/$(database)/documents/boxes/$(code)).data.openAt);
      allow create: if request.auth != null && request.resource.data.ownerUid == request.auth.uid;
      allow delete: if request.auth != null && resource.data.ownerUid == request.auth.uid;
    }
  }
  ```
  - `openAt` は送り主のタイムゾーンでの開ける日 0:00。受け取り側の判定もこの時刻を使う
- ルールは `firebase/firestore.rules` としてリポジトリに置く（秘密情報ではない）
- 送り主が箱を削除したら、Firestore 側も削除する
- **匿名 ID の喪失（判断：こちら）**：アプリ削除やシミュレータのリセットで匿名 ID は失われ、以後その端末から自分が送った Firestore 上の箱を削除できない。今回は受け入れ、README・記事・プライバシーポリシーに明記する（v2 で Sign in with Apple 連携や自動削除を検討）
- **Firebase の準備はユーザーが行う**（プロジェクト作成、iOS アプリ登録 `com.mn329.okuribako`、匿名認証の有効化、Firestore 作成、`GoogleService-Info.plist` 配置、ルールのデプロイ）。plist が無い間はファイル経由のみで動作確認する

**ファイル経由（補助・オフライン）**
- `.okuribako`：UTType `com.mn329.okuribako`（conforms to `public.json`）を exported type として登録、Document Types に登録 → AirDrop / メッセージで届いたファイルをタップするとアプリで開き追加
- 中身（`OkuribakoFile: Codable`）：`schemaVersion, id, title, message, openDate (ISO 8601 の絶対時刻、例 2026-12-25T00:00:00+09:00), color, photoBase64?`
- 書き出し：`Transferable`（`FileRepresentation`）で `ShareLink` から送る
- 読み込み：「受け取る」メニュー内「ファイルから」→ `fileImporter`、および `onOpenURL`
- 同じ id の箱は重複追加しない
- ※ ファイル経由は中身を含むため、開ける日前でもファイル解析で見られる。記事とアプリ内で明記

**抽象化（v2 への備え）**
- `protocol BoxDelivery { func send(_ box: Box) async throws -> String; func receive(code: String) async throws -> Box; func fetchContent(for box: Box) async throws -> BoxContent }`
- 実装：`FirestoreDelivery`。写真の置き場所を Cloud Storage に移すときはこの実装だけ変える

### 5.5 開封アニメーション（`docs/design/open-animation.html` が正）
1. **ためる**（長押し 1.2 秒）：床の光の輪が満ちる、箱の震えが強くなる、ふたのすき間から光。25/50/75% で `.impact(.light)`。途中で離すと戻る
2. **リボンがほどける**（~0.45 秒）：蝶結びの輪がしぼみ、端が落ちる。`.impact(.medium)`
3. **リボンが滑り落ちる**（~0.5 秒）：上面の十字が縮み、側面の帯が下へ抜ける
4. **ふたが開く**（~0.9 秒）：浮いてから奥を支点に開く。光の柱と金の粒。`.success`
5. **メッセージが飛び出す**（1.8 秒）：カードがせり上がり、正面を向いて手前へ。位置・大きさ・傾きを別カーブで動かし、途中で止まらない。オーバーシュートなし。箱は奥へ沈み背景が生成りに
6. **読む**：写真のピントが合い、本文が 1 行ずつ浮かぶ

- **3D エンジンは RealityKit（ユーザー決定）**。SceneKit は WWDC25 で soft-deprecated となり RealityKit が推奨のため不採用
  - 箱・ふた：`RealityView` 内で `ModelEntity`（`MeshResource.generateBox(size:cornerRadius:)`）、`PhysicallyBasedMaterial`（箱の色、やや光沢）。ふたは「ヒンジ用の親 Entity（奥の辺を原点）」の子にして、親の回転で開く
  - リボン：帯は薄い box メッシュ。蝶結びの輪は `MeshResource(extruding:)`（SwiftUI の `Path` で輪の形を描いて押し出し）で作る。ほどける動きは輪のスケール・回転・位置のアニメーション（`Entity.move(to:relativeTo:duration:timingFunction:)`）、帯は下へ移動＋フェード（`OpacityComponent`）
  - 光：箱の中に `PointLight`、ふたが開くと強くする。光の柱は加算合成の板、粒子は `ParticleEmitterComponent`
  - ライティング：`DirectionalLight` ＋ 環境光。カメラは `PerspectiveCamera` を固定（`RealityView` の非 AR、`.realityViewCameraControls(.none)`）
  - 長押しの震え・リング：リングは SwiftUI で RealityView の上に重ねる。震えは箱の Entity の transform を毎フレーム更新
- 手紙カード（飛び出す動き以降）は SwiftUI（`keyframeAnimator`）で RealityView の上に重ねる。カードの初期位置は箱の上面の画面座標（カメラ固定なので定数で可、`RealityViewCameraContent.project` が使えれば使う）
- **フォールバック**：RealityKit で見栄えが出ない・時間が足りない場合は、SwiftUI の 2.5D（`rotation3DEffect` で面を組む、`docs/design/open-animation.html` と同じ作り）に切り替える。切り替えた場合は記事に事実を書く
- 「視差効果を減らす」オン時：震え・光・粒子を省き、クロスフェードで手紙を表示

### 5.6 デザイン
- 一覧・作成シートはダーク（黒 #0d0d10 背景）、開封後の手紙は生成り（#f4efe6）
- 書体：タイトル・手紙は New York（`.font(.system(.title, design: .serif))`）、UI は SF Pro
- Liquid Glass：タブバー、toolbar ボタン（iOS 26 標準で自動）、ガラスのトースト／ボタンは `.glassEffect()`
- 余白を広めに。Dynamic Type に追従

### 5.7 プロジェクト構成
```
okuribako/
├─ Okuribako.xcodeproj
├─ Okuribako/
│  ├─ App/        OkuribakoApp.swift, RootView.swift
│  ├─ Models/     Box.swift, BoxColor.swift, OkuribakoFile.swift
│  ├─ Store/      BoxStore.swift, BoxPersistence.swift
│  ├─ Services/   ImageProcessor.swift, BoxDelivery.swift, FirestoreDelivery.swift, ShareCode.swift
│  ├─ Views/      BoxCarouselView.swift, BoxCardView.swift, CreateBoxView.swift, OpenBoxView.swift, ReceiveView.swift
│  ├─ Animation/  GiftBoxScene.swift (RealityKit), LetterView.swift, Confetti
│  └─ Resources/  Assets.xcassets, Info.plist（UTType・URL scheme）
├─ OkuribakoTests/   （Swift Testing）
├─ firebase/firestore.rules
├─ docs/  advent-article.md, notes.md, design/, superpowers/
├─ README.md
└─ .gitignore   （GoogleService-Info.plist, xcuserdata, DerivedData, build/, *.ipa, .DS_Store など）
```
- Bundle ID：`com.mn329.okuribako`（案。最後にまとめて提示）
- Xcode プロジェクトは **XcodeGen**（`project.yml`）で生成し、生成した `Okuribako.xcodeproj` もコミットする（Xcode で開くだけで動くように）。`GoogleService-Info.plist` は `optional: true` のリソースとして参照
- 署名：シミュレータのみで確認する（Team 不要）。実機・TestFlight 配布は今回の範囲外（記事では調べたこととして書く）
- スクリーンショット：シミュレータから `xcrun simctl io booted screenshot` で撮り、`docs/screenshots/` に置く（写真は使わない／サンプルデータのみ）
- Qiita への投稿はユーザーが行う
- Firebase SDK は SPM（firebase-ios-sdk、FirebaseAuth と FirebaseFirestore のみリンク）

### 5.8 テスト
- Swift Testing：残り日数・開けられる判定（日付境界）、`OkuribakoFile` の書き出し→読み込み、画像処理（1600/400 px 以内・EXIF なし・サイズ）、コード生成（文字種・長さ）、BoxStore の重複排除
- Firestore ルールのテストは今回は手動確認（エミュレータは使わない）
- 手動確認（シミュレータ）：完了条件 2〜4 を実施

### 5.9 ドキュメント
- `README.md`：概要、スクショ差し込み位置、開発手順（Xcode で開く、`GoogleService-Info.plist` の配置、Firestore ルールのデプロイ）
- `docs/advent-article.md`：タイトル「エンジニアの特権でクリスマスプレゼントに+アルファする方法」。2,000〜3,000 字。構成：
  1. はじめに（プレゼントは買った、エンジニアなら買えないものを足せる／紙のカードは渡した瞬間に読めるがアプリなら開ける日まで開かない／だから「おくりばこ」を作った）
  2. 作ったもの（箱を作る・一覧のカウントダウン・開封・届ける の 4 点。`【スクリーンショット：箱一覧】` 形式で差し込み位置を明記）
  3. 設計で決めたこと（Flutter ではなく SwiftUI を選んだ理由／@Observable を選んだ理由／**Firebase を選んだ理由と、写真を Firestore に同梱して Spark で動かした工夫、開ける日まで中身を渡さないセキュリティルール**／画像最適化と実測値／汎用形にした理由）
  4. 詰まったところ・調べたこと（実際に起きたことだけ。TestFlight：内部テスターは審査なしだが事前招待が必要でサプライズがバレる可能性、外部テスターは初回審査が必要で逆算が要る）
  5. まとめ（エンジニアの特権は買えないものを足せること／大きなアプリでなくていい）
  - 注意：実装していない機能を作ったと書かない、個人名や相手が特定できる情報を書かない、コードは @Observable モデルなど短い抜粋のみ
- `docs/notes.md`：詰まった点・設計判断・画像の実測値
- 最終まとめ：Bundle ID 案、App Store 説明文案、プライバシーポリシー（Firebase に保存する内容、匿名 ID、保存期間、削除方法、写真の EXIF 除去）

## 5.10 時間が足りない場合の削る順番（承認済み）
- 削らない：3 画面・保存・画像最適化・シード・ファイル経由の受け渡し・ビルド／起動、記事
- **最初に削る**：RealityKit の 3D 表現 → SwiftUI 2.5D に切り替える（開封演出の流れ自体は残す）
- **最後まで残す（どうしても無理な場合のみ削る）**：Firebase で直接届ける機能。削った場合は記事で「次にやること」として書き、完了条件 4 はファイル経由の受け渡しで満たしたとみなす

## 6. builder に任せること
- RealityKit とフォールバックの選択、各アニメーションの細かな値
- カードのサイズ・余白などの細部
- 2 回目以降の開封演出の短縮有無
- ファイル分割の細部

## 7. 今回の決定の経緯（ユーザー判断）
- Flutter → SwiftUI に変更（iOS らしい質感と滑らかさ）
- 最新 Swift（6.2）と iOS 26 のデザインシステム（Liquid Glass）に合わせる
- UI は案 2（カルーセル）、Liquid Glass のボトムタブを使う
- 開封はリボンがほどけ、ふたが開き、メッセージが手前に飛び出す。開け方は長押し
- Firebase を今回から採用（12/23 の公開に間に合わせる）
