---
id: TASK-3
title: Devin から Claude usage へ切り替え
status: Done
assignee: []
created_date: '2026-12-27 13:25'
updated_date: '2026-12-27 13:27'
due_date: '2026-12-27'
labels: []
dependencies: []
ordinal: 3000
---

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 アプリと Pi 拡張が Claude の残量を表示
- [x] #2 Devin 表記を削除
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
結果: ClaudeUsageBar 2.0.0 と Pi 拡張 claude-usage.ts で Claude 残量表示を実データ確認。旧アプリとログイン項目は入替済み。
次の手: push。
詰まり: get_usage は非公開仕様のため CLI 更新で壊れる可能性。
<!-- SECTION:NOTES:END -->
