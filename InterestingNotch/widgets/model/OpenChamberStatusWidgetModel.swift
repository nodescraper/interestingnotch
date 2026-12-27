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
    private nonisolated var statusDirectory: URL {
        let home = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) }
            ?? NSHomeDirectory()
        return URL(fileURLWithPath: home)
            .appendingPathComponent("Library/Application Support/InterestingNotch/openchamber-status", isDirectory: true)
    }

    func read(now: Double = Date().timeIntervalSince1970 * 1000) -> OpenChamberStatusSnapshot {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: statusDirectory, includingPropertiesForKeys: nil) else {
            return .offline
        }

        var sessions: [OpenChamberSessionStatus] = []
        var connected = 0

        for file in files where file.pathExtension == "json" {
            guard let data = try? Data(contentsOf: file),
                  let decoded = try? decoder.decode(OpenChamberStatusFile.self, from: data),
                  now - decoded.heartbeat < heartbeatTimeout
            else { continue }

            connected += 1
            sessions.append(contentsOf: decoded.sessions)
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
                .lazy.compactMap(\.logoAssetName).first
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
        Defaults[.openChamberStatusShowInClosedNotch] && snapshot.headline.isAttentionWorthy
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
