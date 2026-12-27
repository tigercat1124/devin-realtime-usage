# ClaudeUsageBar

<!-- version: 2.0.0 -->

[English README](README.md)

> **Disclaimer**: このコードは AI (Claude) が生成したもので、リポジトリ所有者によるレビューは一切行われていません。実行は自己責任で。
>
> **Disclaimer**: This code was AI-generated (Claude) and has NOT been reviewed by the repository owner. Use at your own risk.

Claude と ChatGPT/Codex のクォータ使用量を macOS メニューバーに表示する小さなアプリ。

`⚡ Cl5h:91% Cl1w:99% Cx5h:80% Cx1w:90%` のように、Claude と ChatGPT/Codex の短時間 / 週次クォータ残り%を表示します（Claude は 5 分、ChatGPT/Codex は 60 秒ごとに更新）。
メニューを開くと、リセット時刻・プラン名・Reset creditsなどを表示します。

## データ取得の仕組み

- Claude は公式 `claude` CLI を起動し、`get_usage` control request を送る
  （モデル呼び出しなし＝クォータ消費なし）。認証は Claude Code に任せ、
  このアプリは token を読まない。公開仕様ではないため CLI 更新で変わる可能性あり。
- ChatGPT/Codex は公式 `codex app-server` を起動し、ローカル JSON-RPC の
  `account/rateLimits/read` を呼ぶ。OAuth token の読み込み・更新は公式クライアントに任せ、
  このアプリは token を直接読まない。Codex がなくても Claude 表示は動き、
  ChatGPT/Codex のエラーだけメニューに出る。

## ビルド・実行

```sh
./build.sh          # swiftc でコンパイル → ClaudeUsageBar.app
open ClaudeUsageBar.app
```

再ビルドしても Info.plist は残るのでビルドは1行です。

## ログイン時に自動起動

```sh
osascript -e 'tell application "System Events" to make login item at end with properties {path:"<abs path>/ClaudeUsageBar.app", hidden:false}'
```

## 要件

- macOS 13+ (Swift 6 でビルド確認)
- Claude Code CLI で Claude サブスクリプションにログイン済みであること (`claude auth login`)
- ChatGPT/Codex usage には Codex CLI または ChatGPT/Codex desktop app が必要。
  ChatGPT アカウントでログイン済みであること（CLI では `codex login`）
