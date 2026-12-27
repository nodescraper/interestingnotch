//
//  OpenCodeLimitsWidgetModel.swift
//  InterestingNotch
//
//  Created by Codex on 2026-08-04.
//
//  OpenCode Go usage is a rolling dollar-metered subscription plan:
//  a 5-hour window, a weekly window, and a monthly window. OpenCode's
//  official console reports each window as a percentage of its dollar cap,
//  plus a countdown to reset. This model polls the public usage endpoint
//  using the `opencode-go` credential saved to OpenCode's auth.json.
//

import AppKit
import Defaults
import Foundation
import SwiftUI

// MARK: - Models

/// One OpenCode Go meter: how much of a window's budget has been consumed,
/// and when that window resets.
struct OpenCodeUsageWindow: Equatable, Identifiable, Sendable {
    /// Matches the API key (`rollingUsage`, `weeklyUsage`, `monthlyUsage`).
    let key: String
    /// Short human label shown in compact UI.
    let label: String
    /// The dollar budget for this window.
    let limitDollars: Double
    /// 0...100 percent of the window budget already consumed.
    let usagePercent: Int
    /// Seconds until this window rolls over.
    let resetInSec: Int

    var id: String { key }

    /// When the window resets, as an absolute date.
    var resetAt: Date {
        Date().addingTimeInterval(TimeInterval(max(resetInSec, 0)))
    }

    /// Dollar value consumed so far in this window.
    var usedDollars: Double {
        limitDollars * Double(usagePercent) / 100.0
    }

    /// Human "4.2 / 12" style summary of used dollars.
    var usedSummary: String {
        let used = String(format: "%.1f", usedDollars)
        let limit = String(format: "%.0f", limitDollars)
        return "\(used) / $\(limit)"
    }

    /// Short colon style, e.g. "5h · 43%".
    var compactSummary: String {
        "\(label) \(usagePercent)%"
    }
}

/// Nil-able published snapshot for the closed-notch display.
struct OpenCodeLimitsSnapshot: Equatable, Sendable {
    let rolling: OpenCodeUsageWindow?
    let weekly: OpenCodeUsageWindow?
    let monthly: OpenCodeUsageWindow?

    init(
        rolling: OpenCodeUsageWindow? = nil,
        weekly: OpenCodeUsageWindow? = nil,
        monthly: OpenCodeUsageWindow? = nil
    ) {
        self.rolling = rolling
        self.weekly = weekly
        self.monthly = monthly
    }

    /// The single most relevant window for a small compact gauge:
    /// prefer the window with the highest usage so the alert stays useful.
    var primary: OpenCodeUsageWindow? {
        [rolling, weekly, monthly]
            .compactMap { $0 }
            .max(by: { $0.usagePercent < $1.usagePercent })
    }

    var ordered: [OpenCodeUsageWindow] {
        [rolling, weekly, monthly].compactMap { $0 }
    }

    var isEmpty: Bool { ordered.isEmpty }
}

// MARK: - Networking

actor OpenCodeLimitsService {
    static let shared = OpenCodeLimitsService()

    private enum OpenCodeGoPlatform {
        static let usageURL = URL(string: "https://opencode.ai/zen/go/v1/usage")
    }

    private let decoder = JSONDecoder()

    struct UsageResponse: Decodable {
        struct Window: Decodable {
            let usagePercent: Int?
            let resetInSec: Int?
        }

        let rollingUsage: Window?
        let weeklyUsage: Window?
        let monthlyUsage: Window?
    }

    /// Reads the `opencode-go` API key from OpenCode's auth.json.
    ///
    /// Auth file lives at `~/.local/share/opencode/auth.json` (cross-platform,
    /// matching the opencode-glm-quota resolver). Falls back to the legacy
    /// `~/.config/opencode/auth.json` path.
    nonisolated func openCodeGoAPIKey() -> String? {
        let candidates = [
            FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent(".local/share/opencode/auth.json"),
            FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent(".config/opencode/auth.json"),
        ]

        for path in candidates where FileManager.default.fileExists(atPath: path.path) {
            guard let data = try? Data(contentsOf: path),
                  let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            else { continue }

            if let entry = root["opencode-go"] as? [String: Any],
               let key = extractKey(from: entry) {
                return key
            }
        }

        return nil
    }

    private nonisolated func extractKey(from entry: [String: Any]) -> String? {
        for keyName in ["apiKey", "api_key", "token", "key", "accessToken", "auth_token"] {
            if let value = entry[keyName] as? String, !value.isEmpty {
                return value
            }
        }
        return nil
    }

    /// Fetch live OpenCode Go usage. Returns nil when the usage endpoint is not
    /// live (currently a 404 for this credential) or the key is absent, so the
    /// widget degrades gracefully.
    func fetchUsage() async throws -> OpenCodeLimitsSnapshot? {
        guard let key = openCodeGoAPIKey(),
              let url = OpenCodeGoPlatform.usageURL else {
            return nil
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let http = response as? HTTPURLResponse else { return nil }
        // Not deployed / not entitled for this account yet.
        guard http.statusCode == 200 else { return nil }

        let decoded: UsageResponse
        do {
            decoded = try decoder.decode(UsageResponse.self, from: data)
        } catch {
            return nil
        }

        return OpenCodeLimitsSnapshot(
            rolling: mapWindow(decoded.rollingUsage, key: "rollingUsage", label: "5h", limitDollars: 12),
            weekly: mapWindow(decoded.weeklyUsage, key: "weeklyUsage", label: "Weekly", limitDollars: 30),
            monthly: mapWindow(decoded.monthlyUsage, key: "monthlyUsage", label: "Monthly", limitDollars: 60)
        )
    }

    private func mapWindow(
        _ window: UsageResponse.Window?,
        key: String,
        label: String,
        limitDollars: Double
    ) -> OpenCodeUsageWindow? {
        guard let window else { return nil }
        return OpenCodeUsageWindow(
            key: key,
            label: label,
            limitDollars: limitDollars,
            usagePercent: max(0, min(100, window.usagePercent ?? 0)),
            resetInSec: max(0, window.resetInSec ?? 0)
        )
    }
}

// MARK: - Runtime Model

@MainActor
final class OpenCodeLimitsWidgetModel: ObservableObject, InteractiveWidgetRuntime {
    let interactiveKind: WidgetManifest.Interactive.Kind = .openCodeLimits
    let widgetID: String

    @Published private(set) var snapshot: OpenCodeLimitsSnapshot?
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var isAvailable = false

    private var refreshTask: Task<Void, Never>?
    private var appIsActive = NSApp.isActive
    private var activityObservers: [NSObjectProtocol] = []

    /// Refresh cadence in seconds. Configurable in Settings.
    var refreshInterval: TimeInterval {
        TimeInterval(max(Defaults[.openCodeLimitsRefreshInterval], 15))
    }

    init(widgetID: String) {
        self.widgetID = widgetID
        registerActivityObservers()
        startPollingLoop()
    }

    deinit {
        refreshTask?.cancel()
        activityObservers.forEach(NotificationCenter.default.removeObserver)
    }

    // MARK: - Compact helper (closed-notch two sides)

    /// Whether the widget has anything meaningful to surface yet.
    var hasLiveData: Bool {
        guard isAvailable, let snapshot else { return false }
        return !snapshot.isEmpty
    }

    /// The window the compact display should lead with.
    func primaryWindow(in snapshot: OpenCodeLimitsSnapshot?) -> OpenCodeUsageWindow? {
        snapshot?.primary
    }

    // MARK: - Polling

    private func startPollingLoop() {
        refreshTask?.cancel()
        refreshTask = Task { @MainActor [weak self] in
            guard let self else { return }
            // Refresh immediately, then on a steady cadence.
            await self.performRefresh()

            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(max(self.refreshInterval, 15)))
                guard !Task.isCancelled else { return }
                await self.performRefresh()
            }
        }
    }

    func refreshNow() async {
        await performRefresh()
    }

    private func performRefresh() async {
        isLoading = true
        defer { isLoading = false }

        do {
            let newSnapshot = try await OpenCodeLimitsService.shared.fetchUsage()
            if let newSnapshot {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                    snapshot = newSnapshot
                    isAvailable = true
                    errorMessage = nil
                }
            } else {
                // Endpoint not live / key missing: keep last data but mark state.
                isAvailable = false
                if snapshot == nil {
                    errorMessage = nil
                }
            }
        } catch {
            errorMessage = error.localizedDescription
            isAvailable = false
        }
    }

    private func registerActivityObservers() {
        activityObservers.append(
            NotificationCenter.default.addObserver(
                forName: NSApplication.willResignActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.appIsActive = false
            }
        )
        activityObservers.append(
            NotificationCenter.default.addObserver(
                forName: NSApplication.didBecomeActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.appIsActive = true
            }
        )
    }
}
