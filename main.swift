// version: 1.1.0
// DevinUsageBar — shows Devin CLI and ChatGPT/Codex quota usage in the macOS menu bar.
// Data source: SeatManagementService/GetUserStatus (same RPC `devin auth status` uses).
// Auth: windsurf_api_key from ~/.local/share/devin/credentials.toml

import AppKit
import Darwin

let CREDENTIALS_PATH = NSHomeDirectory() + "/.local/share/devin/credentials.toml"
let STATUS_URL = "https://server.codeium.com/exa.seat_management_pb.SeatManagementService/GetUserStatus"
let USAGE_PAGE_URL = URL(string: "https://app.devin.ai/settings/usage")!
let CHATGPT_USAGE_PAGE_URL = URL(string: "https://chatgpt.com/settings/usage")!
let REFRESH_SECONDS: TimeInterval = 60

// MARK: - Credentials

enum FetchResult {
    case ok(UsageInfo)
    case noCredentials
    case error(String)
}

struct UsageInfo {
    var planName: String = ""
    var dailyRemaining: Int?
    var weeklyRemaining: Int?
    var dailyReset: Date?
    var weeklyReset: Date?
    var planEnd: Date?
    var overageMicros: String?
}

struct ChatGptUsageWindow {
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
    var primary: ChatGptUsageWindow?
    var secondary: ChatGptUsageWindow?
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
    case appServerExited(String)
    case invalidResponse(String)
    case rpc(String)
    case noRateLimits

    var errorDescription: String? {
        switch self {
        case .codexNotFound:
            return "Codex CLI / ChatGPT app が見つかりません"
        case let .appServerExited(details):
            return details.isEmpty ? "Codex app-server が応答前に終了しました" : "Codex app-server 終了: \(details)"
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

final class CodexUsageService {
    func fetch() throws -> ChatGptUsageInfo {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: try resolveCodexPath())
        process.arguments = ["app-server", "--listen", "stdio://"]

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

        let reader = JSONLineReader(handle: stdout.fileHandleForReading)
        try send([
            "id": 1,
            "method": "initialize",
            "params": [
                "clientInfo": [
                    "name": "devin_usage_bar",
                    "title": "DevinUsageBar",
                    "version": "1.1.0",
                ],
                "capabilities": ["experimentalApi": false],
            ],
        ], to: stdin.fileHandleForWriting)
        _ = try reader.response(id: 1)

        try send(["method": "initialized"], to: stdin.fileHandleForWriting)
        try send(["id": 2, "method": "account/rateLimits/read"], to: stdin.fileHandleForWriting)
        let response = try reader.response(id: 2)

        guard let result = response["result"] as? [String: Any] else {
            throw process.isRunning
                ? ChatGptMonitorError.invalidResponse("missing result")
                : ChatGptMonitorError.appServerExited("")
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

    private func stopProcess(_ process: Process) {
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

    private func parseWindow(_ value: Any?) -> ChatGptUsageWindow? {
        guard let object = value as? [String: Any],
              let used = object["usedPercent"] as? NSNumber else { return nil }
        return ChatGptUsageWindow(
            usedPercent: used.intValue,
            durationMinutes: (object["windowDurationMins"] as? NSNumber)?.intValue,
            resetsAt: (object["resetsAt"] as? NSNumber)?.doubleValue
        )
    }

    private func send(_ object: [String: Any], to handle: FileHandle) throws {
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

    private func resolveCodexPath() throws -> String {
        let fm = FileManager.default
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
        for path in known where fm.isExecutableFile(atPath: path) { return path }

        let shell = Process()
        shell.executableURL = URL(fileURLWithPath: "/bin/zsh")
        shell.arguments = ["-ilc", "command -v codex 2>/dev/null || true"]
        let output = Pipe()
        shell.standardOutput = output
        shell.standardError = FileHandle.nullDevice
        do {
            try shell.run()
        } catch {
            throw ChatGptMonitorError.codexNotFound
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
        throw ChatGptMonitorError.codexNotFound
    }
}

func fetchChatGptUsage() -> ChatGptFetchResult {
    do {
        return .ok(try CodexUsageService().fetch())
    } catch {
        return .error(error.localizedDescription)
    }
}

func loadApiKey() -> String? {
    guard let text = try? String(contentsOfFile: CREDENTIALS_PATH, encoding: .utf8) else { return nil }
    for line in text.components(separatedBy: "\n") {
        if line.hasPrefix("windsurf_api_key") {
            return line
                .components(separatedBy: "=")
                .dropFirst()
                .joined(separator: "=")
                .replacingOccurrences(of: "\"", with: "")
                .trimmingCharacters(in: .whitespaces)
        }
    }
    return nil
}

// MARK: - Fetch

func fetchUsage(apiKey: String) -> FetchResult {
    var req = URLRequest(url: URL(string: STATUS_URL)!)
    req.httpMethod = "POST"
    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    req.timeoutInterval = 15
    let body: [String: Any] = ["metadata": [
        "api_key": apiKey,
        "ide_name": "devin-cli",
        "ide_version": "1.0.0",
        "extension_name": "devin-cli",
        "extension_version": "1.0.0",
    ]]
    req.httpBody = try? JSONSerialization.data(withJSONObject: body)

    let sem = DispatchSemaphore(value: 0)
    var out: FetchResult = .error("no response")
    URLSession.shared.dataTask(with: req) { data, resp, err in
        defer { sem.signal() }
        if let err = err { out = .error(err.localizedDescription); return }
        guard let data = data,
              let http = resp as? HTTPURLResponse, http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let us = json["userStatus"] as? [String: Any]
        else { out = .error("request failed"); return }

        var info = UsageInfo()
        if let ps = us["planStatus"] as? [String: Any] {
            info.dailyRemaining = ps["dailyQuotaRemainingPercent"] as? Int
            info.weeklyRemaining = ps["weeklyQuotaRemainingPercent"] as? Int
            info.overageMicros = ps["overageBalanceMicros"] as? String
            if let t = (ps["dailyQuotaResetAtUnix"] as? String).flatMap(Int64.init) {
                info.dailyReset = Date(timeIntervalSince1970: TimeInterval(t))
            }
            if let t = (ps["weeklyQuotaResetAtUnix"] as? String).flatMap(Int64.init) {
                info.weeklyReset = Date(timeIntervalSince1970: TimeInterval(t))
            }
            if let s = ps["planEnd"] as? String {
                info.planEnd = ISO8601DateFormatter().date(from: s)
            }
            if let pi = ps["planInfo"] as? [String: Any] {
                info.planName = pi["planName"] as? String ?? ""
            }
        }
        out = .ok(info)
    }.resume()
    sem.wait()
    return out
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var lastInfo: UsageInfo?
    private var lastFetched: Date?
    private var lastError: String?
    private var chatInfo: ChatGptUsageInfo?
    private var chatError: String?
    private var isDevinRefreshing = false
    private var isChatGptRefreshing = false

    func applicationDidFinishLaunching(_: Notification) {
        statusItem.button?.image = NSImage(
            systemSymbolName: "bolt.fill",
            accessibilityDescription: "Devin and ChatGPT usage"
        )
        statusItem.button?.imagePosition = .imageLeft
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        refresh()
        Timer.scheduledTimer(withTimeInterval: REFRESH_SECONDS, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    // MARK: Refresh

    func refresh() {
        refreshDevin()
        refreshChatGpt()
    }

    private func refreshDevin() {
        guard !isDevinRefreshing else { return }
        isDevinRefreshing = true
        DispatchQueue.global().async {
            let result: FetchResult
            if let key = loadApiKey() {
                result = fetchUsage(apiKey: key)
            } else {
                result = .noCredentials
            }
            DispatchQueue.main.async {
                self.isDevinRefreshing = false
                self.applyDevin(result: result)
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

    private func applyDevin(result: FetchResult) {
        switch result {
        case let .ok(info):
            lastInfo = info
            lastFetched = Date()
            lastError = nil
        case .noCredentials:
            lastInfo = nil
            lastError = "credentials.toml が見つかりません"
        case let .error(msg):
            lastError = msg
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
        if let d = lastInfo?.dailyRemaining, let w = lastInfo?.weeklyRemaining {
            parts.append("D:\(d)% W:\(w)%")
        }
        if let chat = chatInfo {
            for window in [chat.primary, chat.secondary].compactMap({ $0 }) {
                parts.append("C\(window.label):\(window.remainingPercent)%")
            }
        }
        if parts.isEmpty {
            button.title = lastError == nil && chatError == nil ? " --" : " !"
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

        if let info = lastInfo {
            if !info.planName.isEmpty { menu.addItem(detail("Plan: \(info.planName)")) }
            if let d = info.dailyRemaining {
                var s = "Daily quota 残り \(d)%"
                if let r = info.dailyReset {
                    s += " (リセット \(Self.timeFmt.string(from: r)))"
                }
                menu.addItem(detail(s))
            }
            if let w = info.weeklyRemaining {
                var s = "Weekly quota 残り \(w)%"
                if let r = info.weeklyReset {
                    s += " (リセット \(Self.timeFmt.string(from: r)))"
                }
                menu.addItem(detail(s))
            }
            if let m = info.overageMicros, let micros = Double(m), micros != 0 {
                menu.addItem(detail(String(format: "Overage balance: $%.2f", micros / 1_000_000)))
            }
            if let end = info.planEnd {
                menu.addItem(detail("Plan 終了: \(Self.timeFmt.string(from: end))"))
            }
            if let f = lastFetched {
                menu.addItem(detail("更新: \(Self.timeFmt.string(from: f))"))
            }
        } else {
            menu.addItem(detail(lastError ?? "データなし"))
        }
        if let e = lastError, lastInfo != nil {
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
        let usagePage = NSMenuItem(title: "Devin Usage ページを開く", action: #selector(openUsage), keyEquivalent: "u")
        usagePage.target = self
        menu.addItem(usagePage)
        let chatUsagePage = NSMenuItem(title: "ChatGPT Usage ページを開く", action: #selector(openChatGptUsage), keyEquivalent: "c")
        chatUsagePage.target = self
        menu.addItem(chatUsagePage)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "終了", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func refreshNow() { refresh() }
    @objc private func openUsage() { NSWorkspace.shared.open(USAGE_PAGE_URL) }
    @objc private func openChatGptUsage() { NSWorkspace.shared.open(CHATGPT_USAGE_PAGE_URL) }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
