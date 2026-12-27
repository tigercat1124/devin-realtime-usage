---
id: TASK-1
title: 'Windows 対応: ClaudeUsageBar を Windows で動作させる'
status: To Do
assignee: []
created_date: '2026-10-22 14:41'
labels:
  - windows
  - enhancement
dependencies: []
priority: medium
ordinal: 1000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
## 目的
ClaudeUsageBar を Windows でも動作させる。現在のコードベースは macOS 専用であり、実質的には移植（再実装）タスク。

## 現行コードベースの Windows 固有の問題点

1. **AppKit 全面依存** (main.swift)
   - NSStatusBar / NSApplication / NSMenu / NSMenuItem / NSWorkspace / NSImage など AppKit API で構成。Windows 向け Swift では AppKit が存在せず、コンパイル自体が不可能。System Tray (NotifyIcon) + コンテキストメニューへの全面的な書き換えが必要。

2. **CLI の検出と起動** (main.swift resolveExecutable / withJSONProcess)
   - `/bin/zsh`・`/opt/homebrew/bin` 等の macOS パス、POSIX の `kill` / `read` / `write` に依存。

3. **ビルドスクリプト** (build.sh)
   - POSIX sh + swiftc 前提。Windows では PowerShell / build.ps1 等が必要。macOS でさえ `set -e` + `cd` の最小構成なので移植は軽いが、Windows 版では出力が .exe になる。

4. **ログイン時自動起動** (README の osascript)
   - `osascript ... make login item` は macOS 専用。Windows ではスタートアップフォルダへのショートカット配置、またはレジストリ Run キー (HKCU\Software\Microsoft\Windows\CurrentVersion\Run) が相当。

5. **起動コマンド `open ClaudeUsageBar.app`** — macOS 専用。

6. **.app バンドル + Info.plist** — macOS 専用のパッケージ形式。Windows では .exe 単体または MSIX パッケージが相当。

## 移植可能な部分
- CLI との JSON 行通信とレスポンス解析はプラットフォーム非依存。コアロジックとして分離すれば共用可能。

## 前提調査
- claude / codex CLI の `get_usage` / `app-server` が Windows で同様に動くか
- 実装方針: Swift + WinUI/WinRT で書き直すか、別言語 (C#/Rust 等) にするか
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 claude / codex CLI の Windows での usage 取得可否を確認し、結論を課題コメントに記録している
- [ ] #2 Windows 版の実装方針（言語・フレームワーク）が決定されている
- [ ] #3 Windows 版アプリがシステムトレイに 5h/1w 残量を表示し動作する
<!-- AC:END -->
