# DevinUsageBar

<!-- version: 1.1.0 -->

[日本語版 README はこちら / Japanese README](README.ja.md)

> **Disclaimer**: This code was AI-generated (Claude) and has NOT been reviewed by the repository owner. Use at your own risk.
>
> **Disclaimer**: このコードは AI (Claude) が生成したもので、リポジトリ所有者によるレビューは一切行われていません。実行は自己責任で。

A small macOS menu bar app that shows your Devin CLI and ChatGPT/Codex quota usage.

It displays the remaining quota percentages (e.g. `⚡ D:100% W:50% C5h:80% C1w:90%`)
and refreshes every 60 seconds. Opening the menu shows details such as reset
times, overage balance, reset credits, and plan end date.

## How it works

- Calls the `SeatManagementService/GetUserStatus` RPC
  (`https://server.codeium.com/...`) that the `devin` CLI uses internally —
  the same API behind `devin auth status`.
- Reads `windsurf_api_key` from `~/.local/share/devin/credentials.toml` at
  runtime. The key is never stored in this repository or embedded in the code.
- For ChatGPT/Codex, launches the official `codex app-server` and calls its
  local `account/rateLimits/read` JSON-RPC method. Authentication and token
  refresh stay inside the official Codex/ChatGPT client; this app does not read
  OAuth tokens directly. If Codex is unavailable, Devin usage continues to work
  and the menu shows the ChatGPT/Codex error.

## Build & Run

```sh
./build.sh          # compiles with swiftc → DevinUsageBar.app
open DevinUsageBar.app
```

`Info.plist` survives rebuilds, so building is a single command.

## Launch at login

```sh
osascript -e 'tell application "System Events" to make login item at end with properties {path:"<abs path>/DevinUsageBar.app", hidden:false}'
```

## Requirements

- macOS 13+ (built with Swift 6)
- Logged in to the `devin` CLI (`devin auth status` succeeds)
- For ChatGPT/Codex usage: Codex CLI or ChatGPT/Codex desktop app installed and
  logged in with a ChatGPT account (`codex login` for the CLI)

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Please also read our
[Code of Conduct](CODE_OF_CONDUCT.md) and [Security Policy](SECURITY.md).

## License

[MIT](LICENSE)
