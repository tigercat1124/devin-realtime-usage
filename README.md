# ClaudeUsageBar

<!-- version: 2.0.0 -->

[日本語版 README はこちら / Japanese README](README.ja.md)

> **Disclaimer**: This code was AI-generated (Claude) and has NOT been reviewed by the repository owner. Use at your own risk.
>
> **Disclaimer**: このコードは AI (Claude) が生成したもので、リポジトリ所有者によるレビューは一切行われていません。実行は自己責任で。

A small macOS menu bar app that shows your Claude and ChatGPT/Codex quota usage.

It displays the remaining quota percentages (e.g. `⚡ Cl5h:91% Cl1w:99% Cx5h:80% Cx1w:90%`)
refreshing Claude every 5 minutes and ChatGPT/Codex every 60 seconds. Opening the menu shows details such as reset
times, plan name and reset credits.

## How it works

- For Claude, launches the official `claude` CLI and sends a `get_usage`
  control request (no model call, so no quota is consumed). Authentication
  stays inside Claude Code; this app does not read tokens. This request is not
  a documented interface and may change with CLI updates.
- For ChatGPT/Codex, launches the official `codex app-server` and calls its
  local `account/rateLimits/read` JSON-RPC method. Authentication and token
  refresh stay inside the official Codex/ChatGPT client; this app does not read
  OAuth tokens directly. If Codex is unavailable, Claude usage continues to work
  and the menu shows the ChatGPT/Codex error.

## Build & Run

```sh
./build.sh          # compiles with swiftc → ClaudeUsageBar.app
open ClaudeUsageBar.app
```

`Info.plist` survives rebuilds, so building is a single command.

## Launch at login

```sh
osascript -e 'tell application "System Events" to make login item at end with properties {path:"<abs path>/ClaudeUsageBar.app", hidden:false}'
```

## Requirements

- macOS 13+ (built with Swift 6)
- Claude Code CLI logged in with a Claude subscription (`claude auth login`)
- For ChatGPT/Codex usage: Codex CLI or ChatGPT/Codex desktop app installed and
  logged in with a ChatGPT account (`codex login` for the CLI)

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Please also read our
[Code of Conduct](CODE_OF_CONDUCT.md) and [Security Policy](SECURITY.md).

## License

[MIT](LICENSE)
