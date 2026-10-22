# DevinUsageBar

[日本語版 README はこちら / Japanese README](README.ja.md)

> **Disclaimer**: This code was AI-generated (Claude) and has NOT been reviewed by the repository owner. Use at your own risk.
>
> **Disclaimer**: このコードは AI (Claude) が生成したもので、リポジトリ所有者によるレビューは一切行われていません。実行は自己責任で。

A small macOS menu bar app that shows your Devin CLI quota usage.

It displays the remaining Daily / Weekly quota percentage (e.g. `⚡ D:100% W:50%`)
and refreshes every 60 seconds. Opening the menu shows details such as reset
times, overage balance, and plan end date.

## How it works

- Calls the `SeatManagementService/GetUserStatus` RPC
  (`https://server.codeium.com/...`) that the `devin` CLI uses internally —
  the same API behind `devin auth status`.
- Reads `windsurf_api_key` from `~/.local/share/devin/credentials.toml` at
  runtime. The key is never stored in this repository or embedded in the code.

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

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Please also read our
[Code of Conduct](CODE_OF_CONDUCT.md) and [Security Policy](SECURITY.md).

## License

[MIT](LICENSE)
