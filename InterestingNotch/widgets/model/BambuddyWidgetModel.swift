//
//  BambuddyWidgetModel.swift
//  InterestingNotch
//
//  Live status of the Bambu Lab printers managed by a Bambuddy server on the
//  local network (https://wiki.bambuddy.cool/reference/api/). Polls
//  `GET /api/v1/printers/` and each printer's `/status`, and raises a short
//  notch alert when a print finishes, pauses, fails, reports an error, or a
//  printer goes offline mid-print.
//

import Defaults
import Foundation
import SwiftUI

// MARK: - Models

enum BambuddyPhase: String, Equatable, Sendable {
    case offline, idle, preparing, printing, paused, finished, failed

    /// A print is on the bed and moving (or about to).
    var isActive: Bool { self == .printing || self == .preparing || self == .paused }

    var label: String {
        switch self {
        case .offline: "Offline"
        case .idle: "Idle"
        case .preparing: "Preparing"
        case .printing: "Printing"
        case .paused: "Paused"
        case .finished: "Finished"
        case .failed: "Failed"
        }
    }

    var symbol: String {
        switch self {
        case .offline: "wifi.slash"
        case .idle: "moon.zzz.fill"
        case .preparing: "flame.fill"
        case .printing: "cube.fill"
        case .paused: "pause.fill"
        case .finished: "checkmark"
        case .failed: "xmark"
        }
    }

    var color: Color {
        switch self {
        case .offline: .gray
        case .idle: Color.white.opacity(0.55)
        case .preparing: .orange
        case .printing: Color(red: 0.30, green: 0.85, blue: 0.45)
        case .paused: .yellow
        case .finished: Color(red: 0.35, green: 0.75, blue: 1.0)
        case .failed: .red
        }
    }
}

struct BambuddyPrinter: Identifiable, Equatable, Sendable {
    let id: Int
    let name: String
    let model: String?
    let phase: BambuddyPhase
    let fileName: String?
    /// 0...100
    let progress: Double
    let remainingMinutes: Int?
    let layer: Int?
    let totalLayers: Int?
    let nozzle: Double?
    let bed: Double?
    /// Fault texts the printer reports (errors and warnings, not notices).
    let errors: [String]
    let awaitingPlateClear: Bool

    var hasError: Bool { !errors.isEmpty }
    /// Needs a person: paused, failed or reporting a fault.
    var needsAttention: Bool { phase == .paused || phase == .failed || hasError }
}

struct BambuddySnapshot: Equatable, Sendable {
    let printers: [BambuddyPrinter]

    var active: [BambuddyPrinter] { printers.filter(\.phase.isActive) }
    var needsAttention: Bool { printers.contains(where: \.needsAttention) }

    /// The running print that finishes first, for the closed notch.
    var lead: BambuddyPrinter? {
        active.min { ($0.remainingMinutes ?? .max) < ($1.remainingMinutes ?? .max) }
    }
}

struct BambuddyAlert: Equatable, Sendable {
    let id = UUID()
    let title: String
    let message: String
    let symbol: String
    let color: Color
}

enum BambuddyFormatting {
    static func minutes(_ value: Int) -> String {
        value >= 60 ? "\(value / 60)h \(value % 60)m" : "\(value)m"
    }

    /// Short form for the closed notch: "25m", "2h05".
    static func compactMinutes(_ value: Int) -> String {
        value >= 60 ? String(format: "%dh%02d", value / 60, value % 60) : "\(value)m"
    }
}

// MARK: - API key storage

/// Keeps the API key in a file only this user can read, inside the app's
/// sandbox container. (The Keychain asked for the login password after every
/// rebuild, since each development build has a different signature.)
enum BambuddyKeychain {
    private static var fileURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Bambuddy", isDirectory: true)
            .appendingPathComponent("api-key")
    }

    static func read() -> String? {
        guard let url = fileURL, let key = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    @discardableResult
    static func save(_ key: String) -> Bool {
        guard let url = fileURL else { return false }
        let fm = FileManager.default
        if key.isEmpty { try? fm.removeItem(at: url); return true }
        do {
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                                   attributes: [.posixPermissions: 0o700])
            try Data(key.utf8).write(to: url, options: .atomic)
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            return true
        } catch {
            return false
        }
    }
}

// MARK: - Networking

enum BambuddyError: LocalizedError {
    case notConfigured, badURL, unauthorized, http(Int)

    var errorDescription: String? {
        switch self {
        case .notConfigured: "Add your Bambuddy address and API key in Settings."
        case .badURL: "The Bambuddy address isn't a valid URL."
        case .unauthorized: "Bambuddy refused the API key."
        case .http(let code): "Bambuddy answered with HTTP \(code)."
        }
    }
}

struct BambuddyService: Sendable {
    let baseURL: URL
    let apiKey: String

    private struct PrinterRow: Decodable {
        let id: Int
        let name: String
        let model: String?
        let is_active: Bool?
    }

    private struct StatusRow: Decodable {
        struct Temperatures: Decodable {
            let nozzle: Double?
            let bed: Double?
        }
        struct Fault: Decodable {
            let severity: Int?
            let description: String?
            let full_code: String?
        }
        let connected: Bool?
        let state: String?
        let current_print: String?
        let subtask_name: String?
        let progress: Double?
        let remaining_time: Int?
        let layer_num: Int?
        let total_layers: Int?
        let temperatures: Temperatures?
        let hms_errors: [Fault]?
        let awaiting_plate_clear: Bool?
    }

    init?(urlString: String, apiKey: String) {
        var trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        guard !trimmed.isEmpty, !apiKey.isEmpty else { return nil }
        if !trimmed.contains("://") { trimmed = "http://" + trimmed }
        guard let url = URL(string: trimmed), url.host != nil else { return nil }
        self.baseURL = url
        self.apiKey = apiKey
    }

    private func get<T: Decodable>(_ path: String, as type: T.Type) async throws -> T {
        // Built as a string: the list route needs its trailing slash (404 without).
        guard let url = URL(string: baseURL.absoluteString + "/api/v1/" + path) else { throw BambuddyError.badURL }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue(apiKey, forHTTPHeaderField: "X-API-Key")
        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 || code == 403 { throw BambuddyError.unauthorized }
        guard code == 200 else { throw BambuddyError.http(code) }
        return try JSONDecoder().decode(T.self, from: data)
    }

    func fetch() async throws -> BambuddySnapshot {
        let rows = try await get("printers/", as: [PrinterRow].self).filter { $0.is_active != false }
        let printers = await withTaskGroup(of: (Int, BambuddyPrinter).self) { group in
            for (index, row) in rows.enumerated() {
                group.addTask {
                    let status = try? await get("printers/\(row.id)/status", as: StatusRow.self)
                    return (index, Self.makePrinter(row, status))
                }
            }
            var result: [(Int, BambuddyPrinter)] = []
            for await item in group { result.append(item) }
            return result.sorted { $0.0 < $1.0 }.map(\.1)
        }
        return BambuddySnapshot(printers: printers)
    }

    private static func makePrinter(_ row: PrinterRow, _ status: StatusRow?) -> BambuddyPrinter {
        let phase: BambuddyPhase
        if status?.connected != true {
            phase = .offline
        } else {
            switch status?.state?.uppercased() {
            case "RUNNING": phase = .printing
            case "PREPARE", "SLICING": phase = .preparing
            case "PAUSE": phase = .paused
            case "FINISH": phase = .finished
            case "FAILED": phase = .failed
            default: phase = .idle
            }
        }
        // Severity 1 = error (stopped), 2 = warning (paused); 3 = notice is ignored.
        let errors = (status?.hms_errors ?? [])
            .filter { ($0.severity ?? 0) != 3 }
            .map { $0.description ?? "Printer error \($0.full_code ?? "")" }
        let file = (status?.subtask_name ?? status?.current_print)
            .map { $0.replacingOccurrences(of: ".gcode.3mf", with: "").replacingOccurrences(of: ".3mf", with: "") }
        return BambuddyPrinter(
            id: row.id,
            name: row.name,
            model: row.model,
            phase: phase,
            fileName: file?.isEmpty == false ? file : nil,
            progress: max(0, min(100, status?.progress ?? 0)),
            remainingMinutes: status?.remaining_time,
            layer: status?.layer_num,
            totalLayers: status?.total_layers,
            nozzle: status?.temperatures?.nozzle,
            bed: status?.temperatures?.bed,
            errors: errors,
            awaitingPlateClear: status?.awaiting_plate_clear ?? false
        )
    }
}

// MARK: - Runtime model

@MainActor
final class BambuddyWidgetModel: ObservableObject, InteractiveWidgetRuntime {
    let interactiveKind: WidgetManifest.Interactive.Kind = .bambuddy
    let widgetID: String

    @Published private(set) var snapshot: BambuddySnapshot?
    @Published private(set) var errorMessage: String?
    @Published private(set) var alert: BambuddyAlert?

    private var refreshTask: Task<Void, Never>?
    private var alertTask: Task<Void, Never>?
    private var apiKey: String?
    private var lastPrinters: [Int: BambuddyPrinter] = [:]

    var showsInClosedNotch: Bool { Defaults[.bambuddyShowInClosedNotch] }

    init(widgetID: String) {
        self.widgetID = widgetID
        apiKey = BambuddyKeychain.read()
        restart()
    }

    deinit {
        refreshTask?.cancel()
        alertTask?.cancel()
    }

    /// Call after the address or key changed in Settings.
    func updateCredentials(apiKey: String?) {
        if let apiKey { self.apiKey = apiKey }
        lastPrinters = [:]
        snapshot = nil
        restart()
    }

    func refreshNow() async {
        await performRefresh()
    }

    private func restart() {
        refreshTask?.cancel()
        refreshTask = Task { @MainActor [weak self] in
            while let self, !Task.isCancelled {
                await self.performRefresh()
                let interval = max(Defaults[.bambuddyRefreshInterval], 5)
                try? await Task.sleep(for: .seconds(interval))
            }
        }
    }

    private func performRefresh() async {
        guard let service = BambuddyService(urlString: Defaults[.bambuddyURL], apiKey: apiKey ?? "") else {
            errorMessage = BambuddyError.notConfigured.localizedDescription
            return
        }
        do {
            let next = try await service.fetch()
            detectEvents(in: next)
            withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) {
                snapshot = next
                errorMessage = nil
            }
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "Can't reach Bambuddy."
        }
    }

    // MARK: Alerts

    private func detectEvents(in next: BambuddySnapshot) {
        defer { lastPrinters = Dictionary(next.printers.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }) }
        // The first load only records the current state.
        guard !lastPrinters.isEmpty, Defaults[.bambuddyAlerts] else { return }

        for printer in next.printers {
            guard let old = lastPrinters[printer.id] else { continue }
            if let newError = printer.errors.first(where: { !old.errors.contains($0) }) {
                show(BambuddyAlert(title: printer.name, message: newError, symbol: "exclamationmark.triangle.fill", color: .red))
                continue
            }
            guard old.phase != printer.phase else { continue }
            switch printer.phase {
            case .finished:
                show(BambuddyAlert(title: printer.name, message: "Finished", symbol: "checkmark.circle.fill", color: BambuddyPhase.finished.color))
            case .failed:
                show(BambuddyAlert(title: printer.name, message: "Failed", symbol: "xmark.octagon.fill", color: .red))
            case .paused:
                show(BambuddyAlert(title: printer.name, message: "Paused", symbol: "pause.circle.fill", color: .yellow))
            case .offline where old.phase.isActive:
                show(BambuddyAlert(title: printer.name, message: "Offline", symbol: "wifi.slash", color: .gray))
            case .idle where old.phase == .printing || old.phase == .paused:
                show(BambuddyAlert(title: printer.name, message: "Stopped", symbol: "stop.circle.fill", color: .orange))
            default:
                break
            }
        }
    }

    private func show(_ next: BambuddyAlert) {
        alert = next
        alertTask?.cancel()
        alertTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            self?.alert = nil
        }
    }
}
