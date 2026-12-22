# 引き継ぎメモ（2026-12-22 時点）

## 最初に読むもの
1. `docs/superpowers/specs/2026-12-22-okuribako-design.md` — 承認済みの設計書
2. `docs/superpowers/plans/2026-12-22-okuribako.md` — 実装計画（設計書から変えた点の表がある）
3. `docs/notes.md` — 詰まったところ、実測値、知っていて残したこと

## 状態
- アプリの実装は完了。動かし方とテストの方法は `README.md`
- コードでの受け渡しは、エミュレータと本番の Firebase の両方で、シミュレータ 2 台を使って確認済み。**実機では未確認**
- 記事の下書きは `docs/advent-article.md`、画像は `docs/screenshots/`。投稿はユーザーが 12/23 中に行う
- 公開用の文案は `docs/release.md`

## 残っていること
- 実機での確認
- 記事の投稿

## 注意
- `GoogleService-Info.plist`、Team ID、個人の写真はコミットしない
- firebase コマンドには毎回 `--project` を付ける（別のプロジェクトのルールを上書きしないため）
