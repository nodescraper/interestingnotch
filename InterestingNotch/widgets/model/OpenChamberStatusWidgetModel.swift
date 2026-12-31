//
//  OpenChamberStatusWidgetModel.swift
//  InterestingNotch
//
//  OpenChamber / OpenCode session status. The hook in Tools/openchamber-status
//  writes one JSON file per OpenCode process into
//  ~/Library/Application Support/InterestingNotch/openchamber-status/.
//  This model polls that folder, merges the live files, and derives one
//  headline state for the widget page and the closed notch.
//

import Darwin
import Defaults
import AppKit
import Foundation
import SwiftUI

// MARK: - Models

enum OpenChamberSessionState: String, Codable, Equatable, Sendable {
    case idle
    case thinking
    case tool
    case waiting
    case error
}

struct OpenChamberSessionStatus: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let state: OpenChamberSessionState
    let tool: String?
    let title: String?
    let parentID: String?
    /// Milliseconds since epoch, as written by the hook (`Date.now()`).
    let updatedAt: Double
    let finishedAt: Double?
    /// When the current run began (ms since epoch); nil while idle.
    let startedAt: Double?
    /// OpenCode provider and model of the latest step, e.g. "claude-agent" / "opus".
    let provider: String?
    let model: String?
    /// What the running tool works on: a file name, command or query.
    let toolDetail: String?
    /// Model steps in the current run.
    let steps: Int?
    /// The agent's latest message, clipped by the hook.
    let message: String?
    /// Tokens in the latest step's context, and the model's context window.
    let contextTokens: Double?
    let contextLimit: Double?
    /// Session folder and its name, e.g. "bubbleland".
    let directory: String?
    let project: String?

    var isActive: Bool { state != .idle }

    /// Context use from 0 to 1, when both numbers are known.
    var contextFraction: Double? {
        guard let used = contextTokens, let limit = contextLimit, limit > 0 else { return nil }
        return min(1, max(0, used / limit))
    }

    var headline: OpenChamberStatusSnapshot.Headline {
        switch state {
        case .waiting: .waiting
        case .error: .error
        case .tool: .tool(tool)
        case .thinking: .thinking
        case .idle: .idle
        }
    }

    var runningSince: Date? {
        startedAt.map { Date(timeIntervalSince1970: $0 / 1000) }
    }

    /// Asset name of the provider logo (Assets.xcassets/ProviderLogos), if one matches.
    var logoAssetName: String? {
        OpenChamberProviderLogo.assetName(provider: provider, model: model)
    }
}

/// Maps OpenCode provider and model IDs to the provider logos bundled from OpenChamber.
enum OpenChamberProviderLogo {
    private static let bundled: Set<String> = [
        "anthropic", "bailian-coding-plan", "claude-code", "cline", "command-code", "cursor", "evroc",
        "exe-dev", "github-copilot", "gocode", "google", "llmapi", "lmstudio", "minimax-cn-coding-plan",
        "minimax-coding-plan", "nano-gpt", "ollama", "openai", "openrouter", "typesafe", "wafer-ai",
        "xai", "zai-coding-plan", "zhipuai-coding-plan",
    ]

    private static let aliases: [String: String] = [
        "claude-agent": "claude-code",
        "claude": "claude-code",
        "copilot": "github-copilot",
        "gemini": "google",
        "google-vertex": "google",
        "vertex": "google",
        "zai": "zai-coding-plan",
        "zhipuai": "zhipuai-coding-plan",
        "minimax": "minimax-coding-plan",
        "wafer.ai": "wafer-ai",
    ]

    static func assetName(provider: String?, model: String?) -> String? {
        if let provider = provider?.lowercased() {
            let key = aliases[provider] ?? provider
            if bundled.contains(key) { return "provider-\(key)" }
        }
        // Gateways (opencode, openrouter-like proxies): fall back to the model family.
        guard let model = model?.lowercased() else { return nil }
        let families: [(String, String)] = [
            ("claude", "anthropic"), ("opus", "anthropic"), ("sonnet", "anthropic"), ("haiku", "anthropic"),
            ("gpt", "openai"), ("o3", "openai"), ("o4", "openai"), ("codex", "openai"),
            ("gemini", "google"), ("grok", "xai"), ("glm", "zai-coding-plan"), ("minimax", "minimax-coding-plan"),
        ]
        for (needle, key) in families where model.contains(needle) { return "provider-\(key)" }
        return nil
    }
}

enum OpenChamberToolSymbol {
    static func symbol(for tool: String?) -> String {
        let name = tool?.lowercased() ?? ""
        switch true {
        case name.contains("shell") || name.contains("bash"): return "terminal.fill"
        case name.contains("edit") || name.contains("write") || name.contains("patch"): return "pencil"
        case name.contains("read"): return "doc.text.fill"
        case name.contains("grep") || name.contains("glob") || name.contains("search") || name.contains("find"):
            return "magnifyingglass"
        case name.contains("fetch") || name.contains("web") || name.contains("browser"): return "globe"
        case name.contains("task") || name.contains("subagent") || name.contains("agent"): return "person.2.fill"
        case name.contains("execute"): return "curlybraces"
        default: return "wrench.and.screwdriver.fill"
        }
    }
}

enum OpenChamberFormatting {
    /// "0:42", "12:05", "1:03:12".
    static func elapsed(since start: Date, now: Date = Date()) -> String {
        let total = max(0, Int(now.timeIntervalSince(start)))
        let h = total / 3600, m = total % 3600 / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}

private struct OpenChamberStatusFile: Codable {
    let version: Int
    let pid: Int32
    let heartbeat: Double
    let sessions: [OpenChamberSessionStatus]
    /// Version 2 hooks pick up replies from the notch.
    let canReply: Bool?
}

struct OpenChamberStatusSnapshot: Equatable, Sendable {
    enum Headline: Equatable, Sendable {
        case offline
        case idle
        case finished
        case thinking
        case tool(String?)
        case waiting
        case error
    }

    let headline: Headline
    /// Sessions that are doing something right now, most urgent first.
    let activeSessions: [OpenChamberSessionStatus]
    /// Number of OpenCode processes with a fresh heartbeat.
    let connectedProcesses: Int
    /// Logo of the most recently updated session, so "Done" keeps its provider.
    var recentLogoAssetName: String? = nil
    /// Top-level sessions from the last half hour: active ones first (most
    /// urgent first), then the most recently finished.
    var sessions: [OpenChamberSessionStatus] = []
    /// Session IDs whose OpenCode process accepts replies from the notch.
    var replyableSessionIDs: Set<String> = []
    /// A session finished in the last few seconds (the closed notch only
    /// flashes "finished" briefly). Part of the snapshot so it flips on its own.
    var finishedRecently = false

    static let offline = OpenChamberStatusSnapshot(headline: .offline, activeSessions: [], connectedProcesses: 0)

    var isOnline: Bool { connectedProcesses > 0 }
    var activeCount: Int { activeSessions.count }

    /// The session the compact view features: the most urgent active one.
    var leadSession: OpenChamberSessionStatus? { activeSessions.first }

    var leadLogoAssetName: String? {
        leadSession?.logoAssetName ?? activeSessions.lazy.compactMap(\.logoAssetName).first ?? recentLogoAssetName
    }

    /// Start of the longest-running active session.
    var runningSince: Date? {
        activeSessions.compactMap(\.runningSince).min()
    }
}

extension OpenChamberStatusSnapshot.Headline {
    var label: String {
        switch self {
        case .offline: "Not running"
        case .idle: "Idle"
        case .finished: "Done"
        case .thinking: "Thinking"
        case .tool(let name): name.map { "Running \($0)" } ?? "Running tool"
        case .waiting: "Needs you"
        case .error: "Error"
        }
    }

    var symbol: String {
        switch self {
        case .offline: "wifi.slash"
        case .idle: "moon.zzz.fill"
        case .finished: "checkmark.circle.fill"
        case .thinking: "ellipsis.bubble.fill"
        case .tool: "terminal.fill"
        case .waiting: "hand.raised.fill"
        case .error: "exclamationmark.triangle.fill"
        }
    }

    var color: Color {
        switch self {
        case .offline, .idle: .white.opacity(0.45)
        case .finished: .green
        case .thinking: Color(red: 0.62, green: 0.52, blue: 1.0)
        case .tool: .cyan
        case .waiting: Color(red: 0.98, green: 0.72, blue: 0.30)
        case .error: .red
        }
    }

    /// True when the closed notch should surface this headline.
    var isAttentionWorthy: Bool {
        switch self {
        case .offline, .idle: false
        default: true
        }
    }
}

// MARK: - Reading the hook output

actor OpenChamberStatusReader {
    static let shared = OpenChamberStatusReader()

    /// A process whose heartbeat is older than this is treated as gone.
    private let heartbeatTimeout: Double = 60_000
    /// "Done" and "Error" stay visible this long after the event.
    private let transientWindow: Double = 60_000
    private let errorWindow: Double = 300_000

    private let decoder = JSONDecoder()

    /// The sandboxed app cannot use `NSHomeDirectory()` to reach the real home folder,
    /// so resolve it from the password database. Read-only access is granted by the
    /// home-relative-path entitlement in InterestingNotch.entitlements.
    private static var supportDirectory: URL {
        let home = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) }
            ?? NSHomeDirectory()
        return URL(fileURLWithPath: home)
            .appendingPathComponent("Library/Application Support/InterestingNotch", isDirectory: true)
    }

    private nonisolated var statusDirectory: URL {
        Self.supportDirectory.appendingPathComponent("openchamber-status", isDirectory: true)
    }

    /// Reply requests for the hook. Writable through the read-write
    /// home-relative-path entitlement for this one folder.
    static var replyDirectory: URL {
        supportDirectory.appendingPathComponent("openchamber-replies", isDirectory: true)
    }

    func read(now: Double = Date().timeIntervalSince1970 * 1000) -> OpenChamberStatusSnapshot {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: statusDirectory, includingPropertiesForKeys: nil) else {
            return .offline
        }

        var sessions: [OpenChamberSessionStatus] = []
        var replyable: Set<String> = []
        var connected = 0

        for file in files where file.pathExtension == "json" {
            guard let data = try? Data(contentsOf: file),
                  let decoded = try? decoder.decode(OpenChamberStatusFile.self, from: data),
                  now - decoded.heartbeat < heartbeatTimeout
            else { continue }

            connected += 1
            sessions.append(contentsOf: decoded.sessions)
            if decoded.canReply == true { replyable.formUnion(decoded.sessions.map(\.id)) }
        }

        guard connected > 0 else { return .offline }

        let active = sessions
            .filter { $0.state != .idle }
            .sorted { Self.rank($0.state) > Self.rank($1.state) }

        let headline: OpenChamberStatusSnapshot.Headline
        if active.contains(where: { $0.state == .waiting }) {
            headline = .waiting
        } else if sessions.contains(where: { $0.state == .error && now - $0.updatedAt < errorWindow }) {
            headline = .error
        } else if let tool = active.first(where: { $0.state == .tool }) {
            headline = .tool(tool.tool)
        } else if active.contains(where: { $0.state == .thinking }) {
            headline = .thinking
        } else if sessions.contains(where: { ($0.finishedAt.map { now - $0 < transientWindow }) ?? false }) {
            headline = .finished
        } else {
            headline = .idle
        }

        return OpenChamberStatusSnapshot(
            headline: headline,
            activeSessions: active,
            connectedProcesses: connected,
            recentLogoAssetName: sessions
                .sorted { $0.updatedAt > $1.updatedAt }
                .lazy.compactMap(\.logoAssetName).first,
            sessions: sessions
                .filter { $0.parentID == nil }
                .sorted {
                    let (a, b) = (Self.rank($0.state), Self.rank($1.state))
                    return a != b ? a > b : $0.updatedAt > $1.updatedAt
                },
            replyableSessionIDs: replyable,
            finishedRecently: sessions.contains { ($0.finishedAt.map { now - $0 < 8_000 }) ?? false }
        )
    }

    private static func rank(_ state: OpenChamberSessionState) -> Int {
        switch state {
        case .waiting: 4
        case .error: 3
        case .tool: 2
        case .thinking: 1
        case .idle: 0
        }
    }
}

// MARK: - Runtime Model

@MainActor
final class OpenChamberStatusWidgetModel: ObservableObject, InteractiveWidgetRuntime {
    let interactiveKind: WidgetManifest.Interactive.Kind = .openChamberStatus
    let widgetID: String

    @Published private(set) var snapshot: OpenChamberStatusSnapshot = .offline

    private var pollTask: Task<Void, Never>?

    /// Polling cadence in seconds. The hook file is tiny, so one second feels live.
    private let pollInterval: Duration = .seconds(1)

    init(widgetID: String) {
        self.widgetID = widgetID
        startPollingLoop()
    }

    deinit {
        pollTask?.cancel()
    }

    /// Whether the closed notch should show the status right now.
    var showsInClosedNotch: Bool {
        guard Defaults[.openChamberStatusShowInClosedNotch], snapshot.headline.isAttentionWorthy else { return false }
        // "Finished" is only a brief flash in the closed notch; the tab keeps it longer.
        guard snapshot.headline == .finished else { return true }
        return snapshot.finishedRecently
    }

    // MARK: Actions

    /// Hands a reply to the OpenCode hook, which sends it into the session.
    /// Returns false when the request file couldn't be written.
    @discardableResult
    func sendReply(_ text: String, to sessionID: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let request: [String: Any] = [
            "sessionID": sessionID,
            "text": trimmed,
            "createdAt": Date().timeIntervalSince1970 * 1000,
        ]
        do {
            let dir = OpenChamberStatusReader.replyDirectory
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let data = try JSONSerialization.data(withJSONObject: request)
            let name = "\(Int(Date().timeIntervalSince1970 * 1000))-\(UUID().uuidString)"
            // Write under a non-.json name, then rename, so the hook never reads half a file.
            let tmp = dir.appendingPathComponent("\(name).tmp")
            try data.write(to: tmp)
            try FileManager.default.moveItem(at: tmp, to: dir.appendingPathComponent("\(name).json"))
            return true
        } catch {
            return false
        }
    }

    /// Brings OpenChamber to the front.
    func openOpenChamber() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "dev.openchamber.desktop") else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    private func startPollingLoop() {
        pollTask?.cancel()
        pollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let next = await OpenChamberStatusReader.shared.read()
                if next != self.snapshot {
                    withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                        self.snapshot = next
                    }
                }
                try? await Task.sleep(for: self.pollInterval)
            }
        }
    }
}
