# 引き継ぎメモ（2026-12-22 時点）

このメモを読めば、前のセッションの続きから作業できるようにしてある。

## 最初に読むもの
1. `docs/superpowers/specs/2026-12-22-okuribako-design.md` — **承認済みの設計書（正）**
2. `docs/design/ui-mocks.html` — UI モック（**案2 カルーセルを採用**。案1・3の要素は混ぜない）
3. `docs/design/open-animation.html` — 開封アニメーションの試作（ブラウザで開いて長押し）

## 進め方（ユーザー指定）
- superpowers の流れで進める：設計（済）→ **実装計画（次はここ：superpowers:writing-plans）** → 実装 → 検証
- 計画の保存先：`docs/superpowers/plans/2026-12-22-okuribako.md`
- 期限：**12/23 中に記事公開・アプリ完成**。記事の投稿はユーザーが行う。時間が足りない場合は設計書 5.10：**最初に RealityKit を 2.5D に切り替え、Firebase は最後まで残す**

## 確定した主な決定（詳細は設計書）
- SwiftUI / Swift 6.2（Swift 6 言語モード）/ iOS 26 以上 / `@Observable`
- UI：案2 カルーセル（黒背景・MeshGradient のカード・New York 書体の手紙）、Liquid Glass のボトムタブ（とどいた／つくった）
- 開封：長押し 1.2 秒 → リボンがほどける → ふたが開く → メッセージが手前に飛び出す（途中で止まらない、オーバーシュートなし）
- 3D：**RealityKit**（SceneKit は soft-deprecated のため不採用）。見栄えが出なければ SwiftUI 2.5D にフォールバック
- 届ける：**Firebase（匿名 Auth + Firestore、Spark プラン）**。写真は Firestore に Base64 同梱。開ける日まで中身を渡さないルール。`.okuribako` ファイル経由も補助として残す
- 外部パッケージは Firebase iOS SDK のみ

## 環境の状態
- Xcode 26.0.1 / Swift 6.2 / XcodeGen 2.49.1（`/opt/homebrew/bin/xcodegen`）あり
- iOS 26 シミュレータ：**導入済み**（iOS 26.0.1 ランタイム、端末「iPhone 17」作成済み）。`-destination 'platform=iOS Simulator,name=iPhone 17'` で使える
- ディスク空き：約 17GB（ランタイム導入後）
- GitHub：`gh` は `mn329` でログイン済み。public リポジトリ `okuribako` は**未作成**（初期コミットを push する指示あり）
- Firebase：**ユーザーがプロジェクト作成・iOS アプリ登録（`com.mn329.okuribako`）・匿名認証有効化・Firestore 作成を行い、`GoogleService-Info.plist` を `~/Downloads` に置く予定**。**今ある `~/Downloads/GoogleService-Info.plist` は別アプリ（別プロジェクト）のものなので使わない**。plist は絶対にコミットしない（.gitignore 済み）。plist が無くてもアプリはファイル経由だけで動くように作る

## まだやっていないこと
- 実装計画のレビュー（`docs/superpowers/plans/2026-12-22-okuribako.md` は作成済み）
- Xcode プロジェクト作成以降の実装すべて
- README、`docs/advent-article.md`、`docs/notes.md`
- 最後のまとめ（Bundle ID 案、App Store 説明文案、プライバシーポリシー案、詰まった点のメモ）
