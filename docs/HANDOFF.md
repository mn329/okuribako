# 引き継ぎメモ（2026-12-22 時点）

## 最初に読むもの
1. `docs/superpowers/specs/2026-12-22-okuribako-design.md` — 承認済みの設計書
2. `docs/superpowers/plans/2026-12-22-okuribako.md` — 実装計画（設計書から変えた点の表がある）
3. `docs/notes.md` — 詰まったところ、実測値、知っていて残したこと

## 状態
- アプリの実装は完了。動かし方とテストの方法は `README.md`
- コードでの受け渡しは、Firebase エミュレータとシミュレータ 2 台で確認済み。**本番の Firebase と実機では未確認**
- 記事の下書きは `docs/advent-article.md`、画像は `docs/screenshots/`。投稿はユーザーが 12/23 中に行う
- 公開用の文案は `docs/release.md`

## 残っていること
- Firebase プロジェクトの作成と、セキュリティルールの反映（手順は README）
- GitHub の公開リポジトリ `okuribako` の作成と push

## 注意
- `GoogleService-Info.plist`、Team ID、個人の写真はコミットしない
- firebase コマンドには毎回 `--project` を付ける（別のプロジェクトのルールを上書きしないため）
