# DevinUsageBar

<!-- version: 1.1.0 -->

[English README](README.md)

> **Disclaimer**: このコードは AI (Claude) が生成したもので、リポジトリ所有者によるレビューは一切行われていません。実行は自己責任で。
>
> **Disclaimer**: This code was AI-generated (Claude) and has NOT been reviewed by the repository owner. Use at your own risk.

Devin CLI と ChatGPT/Codex のクォータ使用量を macOS メニューバーに表示する小さなアプリ。

`⚡ D:100% W:50% C5h:80% C1w:90%` のように、Devin Daily / Weekly と ChatGPT/Codex の短時間 / 週次クォータ残り%を 60 秒ごとに更新します。
メニューを開くと、リセット時刻・Overage 残高・Reset credits・プラン終了日などを表示します。

## データ取得の仕組み

- `devin` CLI が内部的に使っている `SeatManagementService/GetUserStatus` RPC
  (`https://server.codeium.com/...`) を直接叩く。`devin auth status` と同じ API。
- 認証は `~/.local/share/devin/credentials.toml` の `windsurf_api_key` を
  実行時に読み込むだけ。キーはコード・リポジトリに一切含めない。
- ChatGPT/Codex は公式 `codex app-server` を起動し、ローカル JSON-RPC の
  `account/rateLimits/read` を呼ぶ。OAuth token の読み込み・更新は公式クライアントに任せ、
  このアプリは token を直接読まない。Codex がなくても Devin 表示は動き、
  ChatGPT/Codex のエラーだけメニューに出る。

## ビルド・実行

```sh
./build.sh          # swiftc でコンパイル → DevinUsageBar.app
open DevinUsageBar.app
```

再ビルドしても Info.plist は残るのでビルドは1行です。

## ログイン時に自動起動

```sh
osascript -e 'tell application "System Events" to make login item at end with properties {path:"<abs path>/DevinUsageBar.app", hidden:false}'
```

## 要件

- macOS 13+ (Swift 6 でビルド確認)
- `devin` CLI でログイン済みであること (`devin auth status` が通ること)
- ChatGPT/Codex usage には Codex CLI または ChatGPT/Codex desktop app が必要。
  ChatGPT アカウントでログイン済みであること（CLI では `codex login`）
