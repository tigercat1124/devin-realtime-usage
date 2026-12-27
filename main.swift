// version: 2.0.1
// ClaudeUsageBar — shows Claude and ChatGPT/Codex quota usage in the macOS menu bar.
// Data source: the official `claude` CLI (`get_usage`) and `codex app-server`.
// Auth stays inside those clients; this app never reads tokens.

import AppKit
import Darwin

let CLAUDE_USAGE_PAGE_URL = URL(string: "https://claude.ai/settings/usage")!
let CHATGPT_USAGE_PAGE_URL = URL(string: "https://chatgpt.com/settings/usage")!
let REFRESH_SECONDS: TimeInterval = 60
// get_usage starts the whole CLI and scans local transcripts, so poll it less often.
let CLAUDE_REFRESH_SECONDS: TimeInterval = 300

struct ClaudeUsageInfo {
    var windows: [(name: String, window: UsageWindow)]
    var planType: String?
    var fetchedAt: Date
}

enum ClaudeFetchResult {
    case ok(ClaudeUsageInfo)
    case error(String)
}

struct UsageWindow {
    var usedPercent: Int
    var durationMinutes: Int?
    var resetsAt: TimeInterval?

    var remainingPercent: Int { max(0, min(100, 100 - usedPercent)) }

    var label: String {
        guard let minutes = durationMinutes else { return "" }
        if minutes % 10080 == 0 { return "\(minutes / 10080)w" }
        if minutes % 1440 == 0 { return "\(minutes / 1440)d" }
        if minutes % 60 == 0 { return "\(minutes / 60)h" }
        return "\(minutes)m"
    }

    var resetDate: Date? {
        resetsAt.map { Date(timeIntervalSince1970: $0) }
    }
}

struct ChatGptUsageInfo {
    var primary: UsageWindow?
    var secondary: UsageWindow?
    var resetCredits: Int?
    var planType: String?
    var fetchedAt: Date
}

enum ChatGptFetchResult {
    case ok(ChatGptUsageInfo)
    case error(String)
}

enum ChatGptMonitorError: LocalizedError {
    case codexNotFound
    case invalidResponse(String)
    case rpc(String)
    case noRateLimits

    var errorDescription: String? {
        switch self {
        case .codexNotFound:
            return "Codex CLI / ChatGPT app が見つかりません"
        case let .invalidResponse(details):
            return "Codex 応答を解析できません: \(details)"
        case let .rpc(details):
            if details.contains("authentication required") {
                return "ChatGPT ログインが必要です (codex login)"
            }
            return "Codex エラー: \(details)"
        case .noRateLimits:
            return "ChatGPT/Codex usage window がありません"
        }
    }
}

final class JSONLineReader {
    private let fd: Int32
    private var buffer = Data()

    init(handle: FileHandle) {
        fd = handle.fileDescriptor
    }

    func nextObject() throws -> [String: Any]? {
        while true {
            if let newline = buffer.firstIndex(of: 0x0A) {
                let line = buffer.prefix(upTo: newline)
                buffer.removeSubrange(...newline)
                guard !line.isEmpty else { continue }
                let value = try JSONSerialization.jsonObject(with: Data(line))
                if let object = value as? [String: Any] { return object }
                continue
            }

            var bytes = [UInt8](repeating: 0, count: 4096)
            let count = Darwin.read(fd, &bytes, bytes.count)
            if count > 0 {
                buffer.append(contentsOf: bytes[0..<count])
                continue
            }
            if count == 0 {
                if buffer.isEmpty { return nil }
                let value = try JSONSerialization.jsonObject(with: buffer)
                buffer.removeAll()
                return value as? [String: Any]
            }
            if errno == EINTR { continue }
            throw ChatGptMonitorError.invalidResponse("read failed: \(String(cString: strerror(errno)))")
        }
    }

    func response(id: Int) throws -> [String: Any] {
        while let object = try nextObject() {
            guard let responseID = object["id"] as? NSNumber, responseID.intValue == id else { continue }
            if let error = object["error"] as? [String: Any] {
                let message = error["message"] as? String ?? String(describing: error)
                throw ChatGptMonitorError.rpc(message)
            }
            return object
        }
        throw ChatGptMonitorError.invalidResponse("app-server closed before response \(id)")
    }
}

// MARK: - Child processes

/// Runs a CLI that speaks JSON lines on stdio, killing it after 20 seconds.
func withJSONProcess<T>(
    _ path: String,
    _ arguments: [String],
    environment: [String: String]? = nil,
    body: (FileHandle, JSONLineReader) throws -> T
) throws -> T {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = arguments
    process.currentDirectoryURL = FileManager.default.temporaryDirectory
    if let environment { process.environment = environment }

    let stdin = Pipe()
    let stdout = Pipe()
    process.standardInput = stdin
    process.standardOutput = stdout
    process.standardError = FileHandle.nullDevice
    try process.run()

    let softTimeout = DispatchWorkItem {
        if process.isRunning { process.terminate() }
    }
    let hardTimeout = DispatchWorkItem {
        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
    }
    DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 20, execute: softTimeout)
    DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 21, execute: hardTimeout)
    defer {
        softTimeout.cancel()
        hardTimeout.cancel()
        try? stdin.fileHandleForWriting.close()
        stopProcess(process)
    }

    return try body(stdin.fileHandleForWriting, JSONLineReader(handle: stdout.fileHandleForReading))
}

func stopProcess(_ process: Process) {
    if process.isRunning { process.terminate() }
    let deadline = Date().addingTimeInterval(1)
    while process.isRunning && Date() < deadline {
        Thread.sleep(forTimeInterval: 0.025)
    }
    if process.isRunning {
        kill(process.processIdentifier, SIGKILL)
    }
    process.waitUntilExit()
}

func send(_ object: [String: Any], to handle: FileHandle) throws {
    var line = try JSONSerialization.data(withJSONObject: object)
    line.append(0x0A)
    let fd = handle.fileDescriptor
    if fcntl(fd, F_SETNOSIGPIPE, 1) == -1 {
        throw ChatGptMonitorError.invalidResponse("fcntl F_SETNOSIGPIPE failed")
    }
    try line.withUnsafeBytes { rawBuffer in
        guard let base = rawBuffer.baseAddress else { return }
        var offset = 0
        while offset < rawBuffer.count {
            let written = Darwin.write(fd, base.advanced(by: offset), rawBuffer.count - offset)
            if written > 0 {
                offset += written
            } else if written < 0 && errno == EINTR {
                continue
            } else {
                throw ChatGptMonitorError.invalidResponse("write failed: \(String(cString: strerror(errno)))")
            }
        }
    }
}

func resolveExecutable(_ name: String, _ known: [String]) -> String? {
    let fm = FileManager.default
    for path in known where fm.isExecutableFile(atPath: path) { return path }

    let shell = Process()
    shell.executableURL = URL(fileURLWithPath: "/bin/zsh")
    shell.arguments = ["-ilc", "command -v \(name) 2>/dev/null || true"]
    let output = Pipe()
    shell.standardOutput = output
    shell.standardError = FileHandle.nullDevice
    do {
        try shell.run()
    } catch {
        return nil
    }
    let shellTimeout = DispatchWorkItem {
        if shell.isRunning { shell.terminate() }
    }
    let shellHardTimeout = DispatchWorkItem {
        if shell.isRunning { kill(shell.processIdentifier, SIGKILL) }
    }
    DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 5, execute: shellTimeout)
    DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 6, execute: shellHardTimeout)
    shell.waitUntilExit()
    shellTimeout.cancel()
    shellHardTimeout.cancel()

    let text = String(data: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    for raw in text.split(separator: "\n").reversed() {
        let candidate = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if candidate.hasPrefix("/"), fm.isExecutableFile(atPath: candidate) { return candidate }
    }
    return nil
}

final class CodexUsageService {
    func fetch() throws -> ChatGptUsageInfo {
        let known = [
            "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex",
            "/Applications/Codex.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex",
            NSHomeDirectory() + "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex",
            NSHomeDirectory() + "/Applications/Codex.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex",
            "/Applications/ChatGPT.app/Contents/Resources/codex",
            "/Applications/Codex.app/Contents/Resources/codex",
            NSHomeDirectory() + "/.codex/packages/standalone/current/codex",
            NSHomeDirectory() + "/.codex/packages/standalone/current/bin/codex",
            "/opt/homebrew/bin/codex",
            "/usr/local/bin/codex",
            NSHomeDirectory() + "/.local/bin/codex",
        ]
        guard let codex = resolveExecutable("codex", known) else { throw ChatGptMonitorError.codexNotFound }
        return try withJSONProcess(codex, ["app-server", "--listen", "stdio://"]) { stdin, reader in
            try read(stdin, reader)
        }
    }

    private func read(_ stdin: FileHandle, _ reader: JSONLineReader) throws -> ChatGptUsageInfo {
        try send([
            "id": 1,
            "method": "initialize",
            "params": [
                "clientInfo": [
                    "name": "claude_usage_bar",
                    "title": "ClaudeUsageBar",
                    "version": "2.0.1",
                ],
                "capabilities": ["experimentalApi": false],
            ],
        ], to: stdin)
        _ = try reader.response(id: 1)

        try send(["method": "initialized"], to: stdin)
        try send(["id": 2, "method": "account/rateLimits/read"], to: stdin)
        let response = try reader.response(id: 2)

        guard let result = response["result"] as? [String: Any] else {
            throw ChatGptMonitorError.invalidResponse("missing result")
        }

        var bucket = result["rateLimits"] as? [String: Any]
        if let byID = result["rateLimitsByLimitId"] as? [String: Any],
           let codex = byID["codex"] as? [String: Any] {
            bucket = codex
        }
        guard let rateLimits = bucket else {
            throw ChatGptMonitorError.invalidResponse("missing rateLimits")
        }

        let primary = parseWindow(rateLimits["primary"])
        let secondary = parseWindow(rateLimits["secondary"])
        if primary == nil && secondary == nil { throw ChatGptMonitorError.noRateLimits }

        var creditCount: Int?
        if let credits = result["rateLimitResetCredits"] as? [String: Any],
           let count = credits["availableCount"] as? NSNumber {
            creditCount = count.intValue
        }

        return ChatGptUsageInfo(
            primary: primary,
            secondary: secondary,
            resetCredits: creditCount,
            planType: rateLimits["planType"] as? String,
            fetchedAt: Date()
        )
    }

    private func parseWindow(_ value: Any?) -> UsageWindow? {
        guard let object = value as? [String: Any],
              let used = object["usedPercent"] as? NSNumber else { return nil }
        return UsageWindow(
            usedPercent: used.intValue,
            durationMinutes: (object["windowDurationMins"] as? NSNumber)?.intValue,
            resetsAt: (object["resetsAt"] as? NSNumber)?.doubleValue
        )
    }
}

func fetchChatGptUsage() -> ChatGptFetchResult {
    do {
        return .ok(try CodexUsageService().fetch())
    } catch {
        return .error(error.localizedDescription)
    }
}

// MARK: - Claude

func parseClaudeUsage(_ response: [String: Any]) -> ClaudeFetchResult {
    guard response["rate_limits_available"] as? Bool == true,
          let limits = response["rate_limits"] as? [String: Any]
    else { return .error("Claude の利用枠を取得できません (claude auth login)") }

    let plain = ISO8601DateFormatter()
    let fractional = ISO8601DateFormatter()
    fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

    let keys = [("five_hour", "5h", 300), ("seven_day", "1w", 10080),
                ("seven_day_opus", "1w Opus", 10080), ("seven_day_sonnet", "1w Sonnet", 10080)]
    let windows: [(name: String, window: UsageWindow)] = keys.compactMap { key, name, minutes in
        guard let object = limits[key] as? [String: Any],
              let used = object["utilization"] as? NSNumber else { return nil }
        let reset = (object["resets_at"] as? String).flatMap { plain.date(from: $0) ?? fractional.date(from: $0) }
        return (name, UsageWindow(
            usedPercent: Int(used.doubleValue.rounded()),
            durationMinutes: minutes,
            resetsAt: reset?.timeIntervalSince1970
        ))
    }
    if windows.isEmpty { return .error("Claude usage window がありません") }
    return .ok(ClaudeUsageInfo(windows: windows, planType: response["subscription_type"] as? String, fetchedAt: Date()))
}

func fetchClaudeUsage() -> ClaudeFetchResult {
    let home = NSHomeDirectory()
    guard let claude = resolveExecutable("claude", [
        home + "/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude",
    ]) else { return .error("Claude Code CLI が見つかりません") }

    // Ignore proxy/API-key overrides so the subscription login is the one reported.
    var environment = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("ANTHROPIC_") }
    environment["USER"] = NSUserName() // claude needs it to find its keychain login
    let arguments = ["-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose",
                     "--setting-sources", "", "--strict-mcp-config", "--no-session-persistence"]
    do {
        return try withJSONProcess(claude, arguments, environment: environment) { stdin, reader in
            try send(["type": "control_request", "request_id": "1", "request": ["subtype": "get_usage"]], to: stdin)
            while let object = try reader.nextObject() {
                guard object["type"] as? String == "control_response",
                      let response = object["response"] as? [String: Any] else { continue }
                guard let usage = response["response"] as? [String: Any] else {
                    return .error("Claude エラー: \(response["error"] as? String ?? "不明")")
                }
                return parseClaudeUsage(usage)
            }
            return .error("claude が応答前に終了しました")
        }
    } catch {
        return .error(error.localizedDescription)
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var claudeInfo: ClaudeUsageInfo?
    private var claudeError: String?
    private var chatInfo: ChatGptUsageInfo?
    private var chatError: String?
    private var isClaudeRefreshing = false
    private var isChatGptRefreshing = false

    func applicationDidFinishLaunching(_: Notification) {
        statusItem.button?.image = NSImage(
            systemSymbolName: "bolt.fill",
            accessibilityDescription: "Claude and ChatGPT usage"
        )
        statusItem.button?.imagePosition = .imageLeft
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        refresh()
        Timer.scheduledTimer(withTimeInterval: CLAUDE_REFRESH_SECONDS, repeats: true) { [weak self] _ in
            self?.refreshClaude()
        }
        Timer.scheduledTimer(withTimeInterval: REFRESH_SECONDS, repeats: true) { [weak self] _ in
            self?.refreshChatGpt()
        }
    }

    // MARK: Refresh

    func refresh() {
        refreshClaude()
        refreshChatGpt()
    }

    private func refreshClaude() {
        guard !isClaudeRefreshing else { return }
        isClaudeRefreshing = true
        DispatchQueue.global().async {
            let result = fetchClaudeUsage()
            DispatchQueue.main.async {
                self.isClaudeRefreshing = false
                self.applyClaude(result: result)
            }
        }
    }

    private func refreshChatGpt() {
        guard !isChatGptRefreshing else { return }
        isChatGptRefreshing = true
        DispatchQueue.global().async {
            let result = fetchChatGptUsage()
            DispatchQueue.main.async {
                self.isChatGptRefreshing = false
                self.applyChatGpt(result: result)
            }
        }
    }

    private func applyClaude(result: ClaudeFetchResult) {
        switch result {
        case let .ok(info):
            claudeInfo = info
            claudeError = nil
        case let .error(msg):
            claudeError = msg
        }
        updateTitle()
    }

    private func applyChatGpt(result: ChatGptFetchResult) {
        switch result {
        case let .ok(info):
            chatInfo = info
            chatError = nil
        case let .error(msg):
            chatError = msg
        }
        updateTitle()
    }

    private func updateTitle() {
        guard let button = statusItem.button else { return }
        var parts: [String] = []
        // Remaining % as "5h/1w"; labels and per-model windows are in the menu.
        func compact(_ prefix: String, _ windows: [UsageWindow]) {
            if windows.isEmpty { return }
            parts.append("\(prefix) " + windows.map { "\($0.remainingPercent)" }.joined(separator: "/"))
        }
        compact("Cl", (claudeInfo?.windows ?? []).filter { !$0.name.contains(" ") }.map(\.window))
        compact("Cx", [chatInfo?.primary, chatInfo?.secondary].compactMap { $0 })
        if parts.isEmpty {
            button.title = claudeError == nil && chatError == nil ? " --" : " !"
        } else {
            button.title = " " + parts.joined(separator: " ")
        }
    }

    // MARK: Menu

    private static let timeFmt: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .short
        f.timeStyle = .short
        return f
    }()

    private func detail(_ text: String) -> NSMenuItem {
        let item = NSMenuItem(title: text, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    func menuWillOpen(_: NSMenu) {
        let menu = statusItem.menu!
        menu.removeAllItems()

        menu.addItem(detail("Claude"))
        if let info = claudeInfo {
            if let plan = info.planType, !plan.isEmpty {
                menu.addItem(detail("Plan: \(plan)"))
            }
            for (name, window) in info.windows {
                var s = "\(name) quota 残り \(window.remainingPercent)%"
                if let reset = window.resetDate {
                    s += " (リセット \(Self.timeFmt.string(from: reset)))"
                }
                menu.addItem(detail(s))
            }
            menu.addItem(detail("更新: \(Self.timeFmt.string(from: info.fetchedAt))"))
        } else {
            menu.addItem(detail(claudeError ?? "データなし"))
        }
        if let e = claudeError, claudeInfo != nil {
            menu.addItem(detail("最後の取得でエラー: \(e)"))
        }

        menu.addItem(.separator())
        menu.addItem(detail("ChatGPT/Codex"))
        if let info = chatInfo {
            if let plan = info.planType, !plan.isEmpty {
                menu.addItem(detail("Plan: \(plan)"))
            }
            for window in [info.primary, info.secondary].compactMap({ $0 }) {
                let name = window.label.isEmpty ? "window" : window.label
                var s = "\(name) quota 残り \(window.remainingPercent)%"
                if let reset = window.resetDate {
                    s += " (リセット \(Self.timeFmt.string(from: reset)))"
                }
                menu.addItem(detail(s))
            }
            if let credits = info.resetCredits, credits > 0 {
                menu.addItem(detail("Reset credits: \(credits)"))
            }
            menu.addItem(detail("更新: \(Self.timeFmt.string(from: info.fetchedAt))"))
        } else {
            menu.addItem(detail(chatError ?? "データなし"))
        }
        if let e = chatError, chatInfo != nil {
            menu.addItem(detail("最後の取得でエラー: \(e)"))
        }

        menu.addItem(.separator())
        let refresh = NSMenuItem(title: "今すぐ更新", action: #selector(refreshNow), keyEquivalent: "r")
        refresh.target = self
        menu.addItem(refresh)
        let usagePage = NSMenuItem(title: "Claude Usage ページを開く", action: #selector(openUsage), keyEquivalent: "u")
        usagePage.target = self
        menu.addItem(usagePage)
        let chatUsagePage = NSMenuItem(title: "ChatGPT Usage ページを開く", action: #selector(openChatGptUsage), keyEquivalent: "c")
        chatUsagePage.target = self
        menu.addItem(chatUsagePage)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "終了", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func refreshNow() { refresh() }
    @objc private func openUsage() { NSWorkspace.shared.open(CLAUDE_USAGE_PAGE_URL) }
    @objc private func openChatGptUsage() { NSWorkspace.shared.open(CHATGPT_USAGE_PAGE_URL) }
}

if CommandLine.arguments.contains("--self-check") {
    let sample: [String: Any] = ["rate_limits_available": true, "rate_limits": [
        "five_hour": ["utilization": 9, "resets_at": "2026-01-01T00:00:00.5+00:00"],
        "seven_day": ["utilization": 120, "resets_at": "2026-01-01T00:00:00+00:00"],
        "seven_day_opus": NSNull(),
    ]]
    guard case let .ok(info) = parseClaudeUsage(sample) else { fatalError("parse failed") }
    precondition(info.windows.map(\.name) == ["5h", "1w"])
    precondition(info.windows.map(\.window.remainingPercent) == [91, 0])
    precondition(info.windows.allSatisfy { $0.window.resetDate != nil })
    guard case .error = parseClaudeUsage(["rate_limits_available": false]) else { fatalError("expected error") }
    print("self-check OK")
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
