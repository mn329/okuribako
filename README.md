# おくりばこ

大切な日に開くメッセージ箱を作って、相手に届けられる iOS アプリです。箱は「開ける日」まで開きません。

| 箱一覧 | 箱を作る | 思い出が浮かぶ | 手紙 |
|---|---|---|---|
| ![箱一覧](docs/screenshots/list.png) | ![箱を作る](docs/screenshots/create.png) | ![思い出が浮かぶ](docs/screenshots/memories.png) | ![手紙](docs/screenshots/letter.png) |

- **作る**：タイトル、メッセージ、写真、開ける日、箱の色を選ぶ。クリスマスや誕生日など 8 種類のテンプレートから始められる
- **飾る**：開けたあとの便箋・書体・演出（雪、花びら、紙吹雪など）を選び、プレビューで確かめる
- **残す**：開けたあとのカードを、保存用のレイアウトの画像にして、プレビューで確かめてから写真アプリに保存する。LINE や Instagram などにも共有できる。画像は、ストーリーズにそのまま載る縦長
- **フレンド**：Apple か Google でログインし、コードを一度交換すれば、次からは相手を選ぶだけで届く。相手の「とどいた」に並び、アプリを閉じていても「〇〇さんからプレゼントが届きました」とすぐに知らせる
- **探す**：ユーザー ID の一部で探して申請できる。相手が承認するとフレンドになる。検索に出るのは、出ることを選んだ人だけ
- **アカウント**：ログインが要るのはフレンド機能だけ。機種変更しても、名前とフレンドが戻る。箱を作る・開ける、コードで届けるのは、ログインしなくてもできる
- **待つ**：一覧と、ホーム画面・ロック画面のウィジェットに残り日数が出る。早く開けようとすると、箱が揺れて断られる
- **開ける**：長押しすると、リボンがほどけ、ふたが開き、思い出の写真（6 枚まで）が浮かんでから、手紙が飛び出す（箱は RealityKit）
- **届ける**：8 桁のコード（Firebase 経由）で送る。Firebase を設定していないビルドでは、代わりに `.okuribako` ファイル（AirDrop など）で送る

## 必要なもの

- Xcode 26 以降 / iOS 26 以降（送る側・受け取る側とも）
- コードで届けるときだけ：Firebase プロジェクト（無料の Spark プランで動きます。すぐに届く通知だけは、従量制の Blaze プランが要ります）

## 動かす

1. `Okuribako.xcodeproj` を Xcode で開く
2. シミュレータを選んで実行する

Firebase を設定しなくても動きます。その場合、受け渡しはファイルだけになります。

実機で動かすときは、`Config/Local.xcconfig` を作って Team ID を書きます（コミットされません）。

```
DEVELOPMENT_TEAM = あなたの Team ID
```

Bundle ID と App Group（`group.com.mn329.okuribako`）は、自分のものに変えてください。App Group は、アプリからウィジェットに残り日数を渡すために使います。

プロジェクトファイルは [XcodeGen](https://github.com/yonaskolb/XcodeGen) で作っています。ファイルを増やしたり `project.yml` を変えたりしたら、`xcodegen generate` を実行してください。

## コードで届けられるようにする（Firebase）

1. Firebase でプロジェクトを作り、iOS アプリ（Bundle ID：`com.mn329.okuribako`）を登録する
2. `GoogleService-Info.plist` をリポジトリの直下に置く（コミットされません。Bundle ID が違うファイルは無視します）
3. Firestore（東京リージョン）の作成、セキュリティルールの反映、匿名認証の有効化をまとめて行う

```sh
cd firebase
firebase deploy --only firestore:rules,auth --project <プロジェクト ID>
```

### 通知（無くても動きます）

Blaze プランにして、APNs の認証キー（`.p8`）を Firebase の「プロジェクトの設定 → Cloud Messaging」に登録してから、関数を反映します。

```sh
cd firebase/functions && npm install && cd ..
firebase deploy --only functions --project <プロジェクト ID>
```

反映しない場合は、iOS がときどきアプリを裏で起こしたときに確認するので、通知が遅れることがあります。

### ログイン（Apple / Google）

Firebase の管理画面の Authentication → ログイン方法で、Apple と Google を有効にします。

- **Google**：有効にしたあとに `GoogleService-Info.plist` を取り直し、その中の `REVERSED_CLIENT_ID` を `Config/Local.xcconfig` に書きます。無ければ、Google のボタンは出ません

```
GOOGLE_URL_SCHEME = com.googleusercontent.apps.…
```

- **Apple**：「Apple でサインイン」には、有料の Apple Developer Program が要ります。無料のチームで実機に入れるときは、`project.yml` の `com.apple.developer.applesignin` を消して `xcodegen generate` を実行してください

### 中身が先に見えない仕組み

箱の外側（タイトル・色・開ける日）と中身（メッセージ・写真）を別のドキュメントに分け、[セキュリティルール](firebase/firestore.rules)で、開ける日を過ぎるまで送り主以外の読み取りを拒否しています。端末の時計を進めても中身は取れません。

`.okuribako` ファイルは中身を含むため、この保護は効きません。

## テスト

```sh
# 単体テスト
xcodebuild test -project Okuribako.xcodeproj -scheme Okuribako -destination 'platform=iOS Simulator,name=iPhone 17'

# セキュリティルール（Node.js・Java・Firebase CLI が必要）
npm --prefix firebase/tests install
(cd firebase && firebase emulators:exec --only firestore --project demo-okuribako 'npm --prefix tests test')

# エミュレータを使った送受信の結合テスト
firebase/test-emulator.sh
```

画面を操作するテストは、スキーム `OkuribakoUITests` にあります。

## 知っておいてほしいこと

- ログインしなければ匿名の利用者として動き、フレンド機能は使えません。ログインして戻るのは名前とフレンドで、箱は戻りません。どの箱を送ったかは端末の中だけに記録しているので、アプリを消すと、送った箱をサーバーから消せなくなります。
- 受け取った箱の中身は、開けるときに取りに行きます。相手が開ける前に送り主が箱を削除すると、相手は開けられなくなります。
- 写真は長辺 1600px 以下（思い出の写真は 1000px 以下）の JPEG にし、位置情報などのメタデータを取り除いてから保存・送信します。

設計の詳細は [docs/superpowers/specs](docs/superpowers/specs/2026-12-22-okuribako-design.md) にあります。
