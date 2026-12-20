# Release Notes

<!-- version: 1.1.0 -->

## v1.1.0 - 2026-12-20

### 変更点

- ChatGPT/Codex の quota 残量をメニューバーと詳細メニューに追加
- 公式 `codex app-server` の `account/rateLimits/read` を利用し、OAuth token 管理を公式クライアントへ委譲
- ChatGPT Usage ページを開くメニュー項目を追加
- Codex 側の異常終了・ハングが Devin 更新を止めないよう取得処理を分離
- アプリバージョンを 1.1.0 へ更新

### やったこと・背景

- Devin だけでなく ChatGPT/Codex の利用枠も同じメニューバーで確認できるようにした
- 認証情報を直接扱わず、Codex CLI / ChatGPT app の既存ログインを再利用する方式にした

### 対象ファイル

- `main.swift`
- `DevinUsageBar.app/Contents/Info.plist`
- `README.md`
- `README.ja.md`
