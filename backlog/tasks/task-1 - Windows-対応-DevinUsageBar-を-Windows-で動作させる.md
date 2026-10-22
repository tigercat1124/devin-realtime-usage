---
id: TASK-1
title: 'Windows 対応: DevinUsageBar を Windows で動作させる'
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
DevinUsageBar を Windows でも動作させる。現在のコードベースは macOS 専用であり、実質的には移植（再実装）タスク。

## 現行コードベースの Windows 固有の問題点

1. **AppKit 全面依存** (main.swift)
   - NSStatusBar / NSApplication / NSMenu / NSMenuItem / NSWorkspace / NSImage など AppKit API で構成。Windows 向け Swift では AppKit が存在せず、コンパイル自体が不可能。System Tray (NotifyIcon) + コンテキストメニューへの全面的な書き換えが必要。

2. **資格情報パス** (main.swift CREDENTIALS_PATH)
   - `NSHomeDirectory() + "/.local/share/devin/credentials.toml"` と XDG 形式パス・`/` 区切りをハードコード。Windows では devin CLI の資格情報の配置場所が異なる可能性が高い (%APPDATA% 等)。そもそも devin CLI が Windows 対応しているかの確認が前提。

3. **CRLF パースバグ** (main.swift loadApiKey)
   - `components(separatedBy: "\n")` で分割後 `.trimmingCharacters(in: .whitespaces)` はスペース/タブのみ除去し `\r` を残す。CRLF 改行の credentials.toml だと API キー末尾に `\r` が混入し認証失敗する。`.whitespacesAndNewlines` への変更が必要。

4. **ビルドスクリプト** (build.sh)
   - POSIX sh + swiftc 前提。Windows では PowerShell / build.ps1 等が必要。macOS でさえ `set -e` + `cd` の最小構成なので移植は軽いが、Windows 版では出力が .exe になる。

5. **ログイン時自動起動** (README の osascript)
   - `osascript ... make login item` は macOS 専用。Windows ではスタートアップフォルダへのショートカット配置、またはレジストリ Run キー (HKCU\Software\Microsoft\Windows\CurrentVersion\Run) が相当。

6. **起動コマンド `open DevinUsageBar.app`** — macOS 専用。

7. **.app バンドル + Info.plist** — macOS 専用のパッケージ形式。Windows では .exe 単体または MSIX パッケージが相当。

## 移植可能な部分
- GetUserStatus RPC の呼び出し・JSON レスポンス解析・TOML のキー抽出ロジックはプラットフォーム非依存。コアロジックとして分離すれば共用可能（Windows Swift では URLSession → FoundationNetworking）。

## 前提調査
- devin CLI 自体が Windows をサポートしているか（サポート外なら credentials.toml が存在せず本アプリの移植意義が薄い）
- 実装方針: Swift + WinUI/WinRT で書き直すか、別言語 (C#/Rust 等) にするか
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 devin CLI の Windows サポート有無を確認し、結論を課題コメントに記録している
- [ ] #2 Windows 版の実装方針（言語・フレームワーク）が決定されている
- [ ] #3 loadApiKey の CRLF 問題が解消されている（trimmingCharacters を .whitespacesAndNewlines に変更する等）
- [ ] #4 Windows 版アプリがシステムトレイに Daily/Weekly 残量を表示し動作する
<!-- AC:END -->
