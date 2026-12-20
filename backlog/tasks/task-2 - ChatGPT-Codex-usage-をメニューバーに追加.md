---
id: TASK-2
title: ChatGPT/Codex usage をメニューバーに追加
status: Done
assignee: []
created_date: '2026-12-20 07:13'
updated_date: '2026-12-20 07:56'
due_date: '2026-12-20'
labels: []
dependencies: []
priority: medium
type: enhancement
ordinal: 2000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Devin usage に加えて ChatGPT/Codex subscription quota (5時間/週次) を表示する
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 公式 codex app-server の account/rateLimits/read から quota を取得できる
- [x] #2 Codex 不在・未ログインでも既存 Devin 表示を壊さずエラー表示する
- [x] #3 ./build.sh が成功する
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
検証: fake codex app-server を使った JSONL/parse 結合テスト成功。Codex 不在時エラーテスト成功。./build.sh 成功。実機の ChatGPT ログイン環境はこのMacにないため live API 応答は未検証。

追加検証: SIGPIPE相当の早期終了 fake server でアプリ側 error path 継続を確認。SIGTERM無視 fake server は hard kill により約21秒で bounded failure になることを確認。Devin/ChatGPT fetch は独立タスク化済み。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
ChatGPT/Codex quota を公式 codex app-server 経由で取得し、残量%・リセット時刻・reset credits を表示。Devin 取得と独立させ、Codex 不在時はメニューにエラーを出す。
<!-- SECTION:FINAL_SUMMARY:END -->
