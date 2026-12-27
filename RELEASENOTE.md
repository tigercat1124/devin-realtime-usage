# Release Notes

<!-- version: 2.0.1 -->

## v2.0.1 - 2026-12-27

### 変更点

- メニューバー表記を短縮（`Cl 91/99 Cx 80/90`、5h/1w の順）

### やったこと・背景

- 表示が長いため

### 対象ファイル

- `main.swift`, `Info.plist`, README

## v2.0.0 - 2026-12-27

### 変更点

- 表示対象を Claude に切り替え（公式 `claude` CLI の `get_usage` を利用、5 分ごと更新）
- アプリ名を ClaudeUsageBar に変更（Bundle ID `com.local.ClaudeUsageBar`）
- メニューバー表記を Claude `Cl…` / ChatGPT `Cx…` に変更
- `--self-check` を追加し CI で実行

### やったこと・背景

- 利用ツールを Claude へ移行したため

### 対象ファイル

- `main.swift`, `ClaudeUsageBar.app/Contents/Info.plist`, `build.sh`, CI, 各ドキュメント

## v1.1.0 - 2026-12-20

### 変更点

- ChatGPT/Codex の quota 残量をメニューバーと詳細メニューに追加
- 公式 `codex app-server` の `account/rateLimits/read` を利用し、OAuth token 管理を公式クライアントへ委譲
- ChatGPT Usage ページを開くメニュー項目を追加
- Codex 側の異常終了・ハングが他の更新を止めないよう取得処理を分離
- アプリバージョンを 1.1.0 へ更新

### やったこと・背景

- ChatGPT/Codex の利用枠も同じメニューバーで確認できるようにした
- 認証情報を直接扱わず、Codex CLI / ChatGPT app の既存ログインを再利用する方式にした

### 対象ファイル

- `main.swift`
- `ClaudeUsageBar.app/Contents/Info.plist`
- `README.md`
- `README.ja.md`
