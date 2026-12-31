//
//  OpenChamberUsageView.swift
//  InterestingNotch
//
//  Subscription limits for every provider OpenChamber tracks (Claude, Codex,
//  OpenCode Go, …), read from OpenChamber's local server (`/api/quota`).
//  Its port comes from ~/.config/openchamber/settings.json.
//

import SwiftUI

// MARK: - Model

struct OpenChamberQuotaWindow: Identifiable, Equatable {
    let id: String
    /// 0...100, nil for windows that only count requests.
    let remainingPercent: Double?
    let resetAt: Date?
    let requestCount: Int?

    /// "5h", "Weekly", "30 days"…
    var label: String {
        switch id {
        case "5h": "5h"
        case "7d": "7 days"
        case "30d": "30 days"
        case "daily": "Today"
        case "weekly": "Week"
        case "monthly": "Month"
        default: id.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }
}

struct OpenChamberQuotaProvider: Identifiable, Equatable {
    let id: String
    let name: String
    let plan: String?
    let windows: [OpenChamberQuotaWindow]
    let error: String?
}

@MainActor
final class OpenChamberQuotaModel: ObservableObject {
    static let shared = OpenChamberQuotaModel()

    @Published private(set) var providers: [OpenChamberQuotaProvider] = []
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    private var lastFetch: Date?

    /// OpenChamber's local server, from its settings (falls back to the default port).
    private var baseURL: URL {
        let settings = URL(fileURLWithPath: NSHomeDirectory().components(separatedBy: "/Library/Containers/").first ?? NSHomeDirectory())
            .appendingPathComponent(".config/openchamber/settings.json")
        var port = 57123
        if let data = try? Data(contentsOf: settings),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let saved = json["desktopLocalPort"] as? Int {
            port = saved
        }
        return URL(string: "http://127.0.0.1:\(port)")!
    }

    /// Reloads unless it was loaded in the last minute (or `force`).
    func refresh(force: Bool = false) async {
        if !force, let lastFetch, Date().timeIntervalSince(lastFetch) < 60 { return }
        isLoading = true
        defer { isLoading = false }
        let base = baseURL
        do {
            let (listData, _) = try await URLSession.shared.data(from: base.appendingPathComponent("api/quota/providers"))
            let ids = (try JSONSerialization.jsonObject(with: listData) as? [String: Any])?["providers"] as? [String] ?? []
            let loaded = await withTaskGroup(of: (Int, OpenChamberQuotaProvider?).self) { group in
                for (index, id) in ids.enumerated() {
                    group.addTask { (index, await Self.fetchProvider(id, base: base)) }
                }
                var results: [(Int, OpenChamberQuotaProvider)] = []
                for await (index, provider) in group {
                    if let provider { results.append((index, provider)) }
                }
                return results.sorted { $0.0 < $1.0 }.map(\.1)
            }
            if loaded != providers { providers = loaded }
            errorMessage = nil
            lastFetch = Date()
        } catch {
            errorMessage = "Start OpenChamber to see your usage."
        }
    }

    private nonisolated static func fetchProvider(_ id: String, base: URL) async -> OpenChamberQuotaProvider? {
        guard let (data, _) = try? await URLSession.shared.data(from: base.appendingPathComponent("api/quota/\(id)")),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        if json["configured"] as? Bool == false { return nil }
        let name = json["providerName"] as? String ?? id
        let usage = json["usage"] as? [String: Any]
        let rawWindows = usage?["windows"] as? [String: [String: Any]] ?? [:]
        let order = ["5h", "daily", "7d", "weekly", "30d", "monthly"]
        let windows = rawWindows.compactMap { key, value -> OpenChamberQuotaWindow? in
            let remaining = value["remainingPercent"] as? Double
            let count = (value["value"] as? [String: Any])?["count"] as? Int
            guard remaining != nil || count != nil else { return nil }
            return OpenChamberQuotaWindow(
                id: key,
                remainingPercent: remaining.map { min(max($0, 0), 100) },
                resetAt: (value["resetAt"] as? Double).map { Date(timeIntervalSince1970: $0 / 1000) },
                requestCount: count
            )
        }
        .sorted { (order.firstIndex(of: $0.id) ?? 99, $0.id) < (order.firstIndex(of: $1.id) ?? 99, $1.id) }
        let ok = json["ok"] as? Bool ?? true
        return OpenChamberQuotaProvider(
            id: id,
            name: name,
            plan: (json["planLabel"] as? String)?.capitalized,
            windows: windows,
            error: ok ? nil : (json["error"] as? String ?? "Couldn't load")
        )
    }
}

// MARK: - View

/// The Usage subpage of the OpenChamber tab: one card per provider.
struct OpenChamberUsageView: View {
    @ObservedObject private var model = OpenChamberQuotaModel.shared
    let onBack: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: NotchMetrics.gap) {
            HStack(spacing: 6) {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.7))
                        .frame(width: 22, height: 22)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .help("Agents")
                Text("Usage")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text("Subscription left")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
                Spacer()
                if model.isLoading { ProgressView().controlSize(.mini) }
            }

            if model.providers.isEmpty {
                Text(model.errorMessage ?? (model.isLoading ? "Loading…" : "No providers with limits."))
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.5))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(alignment: .top, spacing: NotchMetrics.gap) {
                    ForEach(model.providers) { provider in
                        providerCard(provider)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .task {
            await model.refresh()
            // Keep it fresh while the page is open.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                await model.refresh(force: true)
            }
        }
    }

    private func providerCard(_ provider: OpenChamberQuotaProvider) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Text(provider.name)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.95))
                    .lineLimit(1)
                if let plan = provider.plan {
                    Text(plan)
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.6))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Color.white.opacity(0.1), in: Capsule())
                }
            }
            if let error = provider.error {
                Text(error)
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.orange.opacity(0.9))
                    .lineLimit(2)
            }
            ForEach(provider.windows.prefix(3)) { window in
                windowRow(window)
            }
            Spacer(minLength: 0)
        }
        .padding(NotchMetrics.cardPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetCardBackground(radius: 14)
    }

    @ViewBuilder
    private func windowRow(_ window: OpenChamberQuotaWindow) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text(window.label)
                    .foregroundStyle(.white.opacity(0.55))
                Spacer(minLength: 4)
                if let remaining = window.remainingPercent {
                    Text("\(Int(remaining.rounded()))% left")
                        .foregroundStyle(Self.color(remaining: remaining))
                        .monospacedDigit()
                } else if let count = window.requestCount {
                    Text("\(count) req")
                        .foregroundStyle(.white.opacity(0.8))
                        .monospacedDigit()
                }
            }
            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
            .lineLimit(1)

            if let remaining = window.remainingPercent {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.1))
                        Capsule()
                            .fill(Self.color(remaining: remaining))
                            .frame(width: max(4, geo.size.width * remaining / 100))
                    }
                }
                .frame(height: 4)
            }
            if let reset = window.resetAt, window.remainingPercent != nil {
                Text("Resets \(Self.resetText(reset))")
                    .font(.system(size: 9.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.35))
                    .lineLimit(1)
            }
        }
    }

    static func color(remaining: Double) -> Color {
        switch remaining {
        case ..<15: .red
        case ..<40: .orange
        default: .green
        }
    }

    static func resetText(_ date: Date) -> String {
        let seconds = date.timeIntervalSinceNow
        if seconds < 60 { return "now" }
        if seconds < 3600 { return "in \(Int(seconds / 60)) min" }
        if seconds < 86_400 { return "in \(Int(seconds / 3600))h \(Int(seconds.truncatingRemainder(dividingBy: 3600) / 60))m" }
        return date.formatted(.dateTime.weekday(.abbreviated).hour().minute())
    }
}
