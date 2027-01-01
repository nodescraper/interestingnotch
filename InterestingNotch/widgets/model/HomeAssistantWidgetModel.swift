//
//  HomeAssistantWidgetModel.swift
//  InterestingNotch
//
//  Lights, switches and sensors from Home Assistant, kept live over its
//  WebSocket API (https://developers.home-assistant.io/docs/api/websocket).
//  Only the chosen entities are subscribed (`subscribe_entities` with
//  `entity_ids`), so busy sensors elsewhere in the house cost nothing.
//  State changes of entities marked for alerts show briefly in the notch.
//

import Defaults
import Foundation
import SwiftUI

// MARK: - Models

struct HAEntity: Identifiable, Equatable {
    let id: String
    let state: String
    let name: String
    /// Material Design icon name, "mdi:…".
    let icon: String
    let deviceClass: String?
    let unit: String?
    /// 0...1 for dimmable lights that are on.
    let brightness: Double?
    let isDimmable: Bool
    let color: Color?
    /// The light can show colors (hs, rgb, xy…).
    var supportsColor = false
    /// White tones in kelvin, for lights that can change them.
    var kelvinRange: ClosedRange<Double>?
    /// Current hue (0...360) and white tone; only the active one is set.
    var hue: Double?
    var kelvin: Double?

    var hasColorControls: Bool { domain == "light" && (supportsColor || kelvinRange != nil) }

    var domain: String { String(id.split(separator: ".").first ?? "") }
    var isToggleable: Bool { ["light", "switch", "input_boolean"].contains(domain) }
    var isUnavailable: Bool { state == "unavailable" || state == "unknown" }
    var isOn: Bool { state == "on" }

    /// "On · 60%", "21.5 °C", "Open"…
    var stateText: String {
        if state == "unavailable" { return "Unavailable" }
        if state == "unknown" { return "Unknown" }
        switch domain {
        case "light":
            if isOn, let brightness { return "On · \(Int((brightness * 100).rounded()))%" }
            return isOn ? "On" : "Off"
        case "switch", "input_boolean":
            return isOn ? "On" : "Off"
        case "binary_sensor":
            return HADefaults.binaryText(deviceClass: deviceClass, on: isOn)
        case "sensor":
            var value = state
            if let number = Double(state), state.contains("."), let decimals = state.split(separator: ".").last, decimals.count > 1 {
                value = String(format: "%.1f", number)
            }
            return [value, unit].compactMap { $0 }.joined(separator: unit == "%" ? "" : " ")
        default:
            return state.capitalized
        }
    }

    /// Lit up on the tile: a light or switch that's on, or a binary sensor
    /// that's triggered (door open, motion…).
    var isActive: Bool {
        (isToggleable || domain == "binary_sensor") && isOn
    }

    var accent: Color {
        switch domain {
        case "light": color ?? Color(red: 1.0, green: 0.78, blue: 0.35)
        case "binary_sensor": Color(red: 1.0, green: 0.62, blue: 0.26)
        default: Color.effectiveAccent
        }
    }
}

/// An entity in the picker (Settings), with its room.
struct HACatalogEntity: Identifiable, Equatable {
    let id: String
    let name: String
    let icon: String
    let area: String?
}

struct HAAlert: Equatable {
    let id = UUID()
    let title: String
    let message: String
    let icon: String
    let color: Color
}

/// Home Assistant's default icons and texts for entities without their own.
enum HADefaults {
    static let domains: Set<String> = ["light", "switch", "input_boolean", "sensor", "binary_sensor"]

    static func icon(domain: String, deviceClass: String?, on: Bool) -> String {
        switch domain {
        case "light": return on ? "mdi:lightbulb" : "mdi:lightbulb-outline"
        case "switch":
            if deviceClass == "outlet" { return on ? "mdi:power-plug" : "mdi:power-plug-off" }
            return on ? "mdi:toggle-switch-variant" : "mdi:toggle-switch-variant-off"
        case "input_boolean": return on ? "mdi:check-circle-outline" : "mdi:close-circle-outline"
        case "binary_sensor":
            switch deviceClass {
            case "door": return on ? "mdi:door-open" : "mdi:door-closed"
            case "garage_door": return on ? "mdi:garage-open" : "mdi:garage"
            case "window": return on ? "mdi:window-open" : "mdi:window-closed"
            case "opening": return on ? "mdi:square-outline" : "mdi:square"
            case "motion": return on ? "mdi:motion-sensor" : "mdi:motion-sensor-off"
            case "occupancy", "presence": return on ? "mdi:home" : "mdi:home-outline"
            case "moisture": return on ? "mdi:water" : "mdi:water-off"
            case "smoke": return on ? "mdi:smoke-detector-alert" : "mdi:smoke-detector"
            case "gas": return on ? "mdi:alert-circle" : "mdi:check-circle"
            case "battery": return on ? "mdi:battery-outline" : "mdi:battery"
            case "connectivity": return on ? "mdi:check-network-outline" : "mdi:close-network-outline"
            case "lock": return on ? "mdi:lock-open-variant" : "mdi:lock"
            case "plug", "power": return on ? "mdi:power-plug" : "mdi:power-plug-off"
            case "vibration": return on ? "mdi:vibrate" : "mdi:crop-portrait"
            case "sound": return on ? "mdi:music-note" : "mdi:music-note-off"
            default: return on ? "mdi:checkbox-marked-circle" : "mdi:radiobox-blank"
            }
        case "sensor":
            switch deviceClass {
            case "temperature": return "mdi:thermometer"
            case "humidity": return "mdi:water-percent"
            case "power": return "mdi:flash"
            case "energy": return "mdi:lightning-bolt"
            case "battery": return "mdi:battery"
            case "illuminance": return "mdi:brightness-5"
            case "pressure", "atmospheric_pressure": return "mdi:gauge"
            case "carbon_dioxide": return "mdi:molecule-co2"
            case "pm25", "pm10", "pm1": return "mdi:air-filter"
            case "voltage": return "mdi:sine-wave"
            case "current": return "mdi:current-ac"
            case "timestamp": return "mdi:clock"
            case "signal_strength": return "mdi:wifi"
            case "gas": return "mdi:meter-gas"
            case "water": return "mdi:water"
            case "monetary": return "mdi:cash"
            default: return "mdi:eye"
            }
        default:
            return "mdi:help-circle-outline"
        }
    }

    static func binaryText(deviceClass: String?, on: Bool) -> String {
        switch deviceClass {
        case "door", "window", "opening", "garage_door": return on ? "Open" : "Closed"
        case "motion", "occupancy", "presence", "smoke", "gas", "carbon_monoxide", "sound", "vibration":
            return on ? "Detected" : "Clear"
        case "moisture": return on ? "Wet" : "Dry"
        case "battery": return on ? "Low" : "Normal"
        case "connectivity": return on ? "Connected" : "Disconnected"
        case "lock": return on ? "Unlocked" : "Locked"
        case "plug", "power": return on ? "Plugged in" : "Unplugged"
        case "problem", "safety", "tamper": return on ? "Problem" : "OK"
        default: return on ? "On" : "Off"
        }
    }
}

// MARK: - Token storage

/// The long-lived access token, in a file only this user can read inside the
/// app's sandbox container.
enum HomeAssistantToken {
    private static var fileURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("HomeAssistant", isDirectory: true)
            .appendingPathComponent("token")
    }

    static func read() -> String? {
        guard let url = fileURL, let token = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    @discardableResult
    static func save(_ token: String) -> Bool {
        guard let url = fileURL else { return false }
        let fm = FileManager.default
        if token.isEmpty { try? fm.removeItem(at: url); return true }
        do {
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                                   attributes: [.posixPermissions: 0o700])
            try Data(token.utf8).write(to: url, options: .atomic)
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            return true
        } catch {
            return false
        }
    }
}

enum HomeAssistantError: LocalizedError {
    case notConfigured, badURL, authFailed, disconnected, failed(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured: "Add your Home Assistant address and access token in Settings."
        case .badURL: "The Home Assistant address isn't a valid URL."
        case .authFailed: "Home Assistant refused the access token."
        case .disconnected: "Not connected to Home Assistant."
        case .failed(let message): message
        }
    }
}

// MARK: - Runtime model

@MainActor
final class HomeAssistantWidgetModel: ObservableObject, InteractiveWidgetRuntime {
    let interactiveKind: WidgetManifest.Interactive.Kind = .homeAssistant
    let widgetID: String

    /// Chosen entities, in the user's order (only those Home Assistant knows).
    @Published private(set) var entities: [HAEntity] = []
    @Published private(set) var isConnected = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var alert: HAAlert?

    private var token: String?
    private var socket: URLSessionWebSocketTask?
    private var connectionTask: Task<Void, Never>?
    private var alertTask: Task<Void, Never>?
    private var nextID = 1
    private var subscriptionID: Int?
    private var pending: [Int: CheckedContinuation<Any?, Error>] = [:]
    /// Raw state and attributes per entity, merged with each diff.
    private var raw: [String: (state: String, attributes: [String: Any])] = [:]
    private var subscribedIDs: [String] = []

    init(widgetID: String) {
        self.widgetID = widgetID
        token = HomeAssistantToken.read()
        reconnect()
    }

    deinit {
        connectionTask?.cancel()
        socket?.cancel(with: .goingAway, reason: nil)
    }

    // MARK: Public

    /// Call after the address, token or chosen entities changed.
    func reconnect(token newToken: String? = nil) {
        if let newToken { token = newToken }
        connectionTask?.cancel()
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
        connectionTask = Task { [weak self] in await self?.runConnectionLoop() }
    }

    func toggle(_ entity: HAEntity) {
        guard entity.isToggleable else { return }
        let domain = entity.domain == "input_boolean" ? "input_boolean" : entity.domain
        callService(domain: domain, service: "toggle", entityID: entity.id)
    }

    func setBrightness(_ entity: HAEntity, to fraction: Double) {
        let percent = Int((min(max(fraction, 0), 1) * 100).rounded())
        if percent == 0 {
            callService(domain: "light", service: "turn_off", entityID: entity.id)
        } else {
            callService(domain: "light", service: "turn_on", entityID: entity.id, data: ["brightness_pct": percent])
        }
    }

    /// Turns the light on in a color (hue 0...360, saturation 0...100).
    func setColor(_ entity: HAEntity, hue: Double, saturation: Double = 100) {
        callService(domain: "light", service: "turn_on", entityID: entity.id,
                    data: ["hs_color": [hue.rounded(), saturation.rounded()]])
    }

    /// Turns the light on in a white tone. Home Assistant converts it to a
    /// color for lights that only do colors.
    func setKelvin(_ entity: HAEntity, to kelvin: Double) {
        callService(domain: "light", service: "turn_on", entityID: entity.id,
                    data: ["color_temp_kelvin": Int(kelvin.rounded())])
    }

    /// Every light, switch and sensor with its room, for the picker.
    func fetchCatalog() async throws -> [HACatalogEntity] {
        async let statesAny = request(["type": "get_states"])
        async let areasAny = request(["type": "config/area_registry/list"])
        async let entitiesAny = request(["type": "config/entity_registry/list"])
        async let devicesAny = request(["type": "config/device_registry/list"])
        let states = (try await statesAny as? [[String: Any]]) ?? []
        let areas = (try await areasAny as? [[String: Any]]) ?? []
        let registry = (try await entitiesAny as? [[String: Any]]) ?? []
        let devices = (try await devicesAny as? [[String: Any]]) ?? []

        let areaNames = Dictionary(areas.compactMap { a -> (String, String)? in
            guard let id = a["area_id"] as? String, let name = a["name"] as? String else { return nil }
            return (id, name)
        }, uniquingKeysWith: { a, _ in a })
        let deviceAreas = Dictionary(devices.compactMap { d -> (String, String)? in
            guard let id = d["id"] as? String, let area = d["area_id"] as? String else { return nil }
            return (id, area)
        }, uniquingKeysWith: { a, _ in a })
        var entityAreas: [String: String] = [:]
        var excluded = Set<String>()
        for entry in registry {
            guard let id = entry["entity_id"] as? String else { continue }
            if entry["hidden_by"] is String || entry["disabled_by"] is String || entry["entity_category"] is String {
                excluded.insert(id)
            }
            if let area = (entry["area_id"] as? String) ?? (entry["device_id"] as? String).flatMap({ deviceAreas[$0] }) {
                entityAreas[id] = areaNames[area]
            }
        }

        return states.compactMap { state -> HACatalogEntity? in
            guard let id = state["entity_id"] as? String,
                  HADefaults.domains.contains(String(id.split(separator: ".").first ?? "")),
                  !excluded.contains(id)
            else { return nil }
            let entity = Self.makeEntity(id: id, state: state["state"] as? String ?? "", attributes: state["attributes"] as? [String: Any] ?? [:])
            return HACatalogEntity(id: id, name: entity.name, icon: entity.icon, area: entityAreas[id])
        }
        .sorted { ($0.area ?? "~", $0.name) < ($1.area ?? "~", $1.name) }
    }

    // MARK: Connection

    private var configuredURL: URL? {
        var text = Defaults[.homeAssistantURL].trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasSuffix("/") { text.removeLast() }
        guard !text.isEmpty else { return nil }
        if !text.contains("://") { text = "http://" + text }
        guard var components = URLComponents(string: text), components.host != nil else { return nil }
        components.scheme = components.scheme == "https" ? "wss" : "ws"
        components.path += "/api/websocket"
        return components.url
    }

    private func runConnectionLoop() async {
        var delay: Double = 2
        while !Task.isCancelled {
            guard let url = configuredURL, let token, !token.isEmpty else {
                errorMessage = HomeAssistantError.notConfigured.localizedDescription
                isConnected = false
                return
            }
            do {
                try await connect(url: url, token: token)
                delay = 2
            } catch HomeAssistantError.authFailed {
                errorMessage = HomeAssistantError.authFailed.localizedDescription
                isConnected = false
                return
            } catch {
                if Task.isCancelled { return }
                errorMessage = "Can't reach Home Assistant. Retrying…"
            }
            isConnected = false
            failPending()
            try? await Task.sleep(for: .seconds(delay))
            delay = min(delay * 2, 60)
        }
    }

    /// One connection: authenticate, subscribe, then read until it drops.
    private func connect(url: URL, token: String) async throws {
        let task = URLSession.shared.webSocketTask(with: url)
        task.maximumMessageSize = 32 * 1024 * 1024
        socket = task
        task.resume()
        defer { task.cancel(with: .goingAway, reason: nil) }

        // auth_required → auth → auth_ok
        _ = try await receiveJSON(task)
        try await send(["type": "auth", "access_token": token], on: task)
        let auth = try await receiveJSON(task)
        guard auth["type"] as? String == "auth_ok" else { throw HomeAssistantError.authFailed }

        isConnected = true
        errorMessage = nil
        raw = [:]
        subscribedIDs = Defaults[.homeAssistantEntities] + Defaults[.homeAssistantAlertEntities].filter {
            !Defaults[.homeAssistantEntities].contains($0)
        }
        if !subscribedIDs.isEmpty {
            let id = nextMessageID()
            subscriptionID = id
            try await send(["id": id, "type": "subscribe_entities", "entity_ids": subscribedIDs], on: task)
        } else {
            entities = []
        }

        while !Task.isCancelled {
            let message = try await receiveJSON(task)
            handle(message)
        }
    }

    private func handle(_ message: [String: Any]) {
        guard let id = message["id"] as? Int else { return }
        switch message["type"] as? String {
        case "event" where id == subscriptionID:
            if let event = message["event"] as? [String: Any] { apply(event) }
        case "result":
            guard let continuation = pending.removeValue(forKey: id) else { return }
            if message["success"] as? Bool == true {
                continuation.resume(returning: message["result"])
            } else {
                let text = (message["error"] as? [String: Any])?["message"] as? String ?? "Request failed."
                continuation.resume(throwing: HomeAssistantError.failed(text))
            }
        default:
            break
        }
    }

    /// Applies a `subscribe_entities` message: "a" added (full), "c" changed
    /// (diff with "+" and "-"), "r" removed.
    private func apply(_ event: [String: Any]) {
        var changedStates: [(id: String, old: String?)] = []
        if let added = event["a"] as? [String: [String: Any]] {
            for (id, value) in added {
                let old = raw[id]?.state
                raw[id] = (value["s"] as? String ?? "", value["a"] as? [String: Any] ?? [:])
                if old != nil, old != raw[id]?.state { changedStates.append((id, old)) }
            }
        }
        if let changed = event["c"] as? [String: [String: Any]] {
            for (id, diff) in changed {
                var entry = raw[id] ?? ("", [:])
                let old = raw[id]?.state
                if let plus = diff["+"] as? [String: Any] {
                    if let state = plus["s"] as? String { entry.state = state }
                    if let attributes = plus["a"] as? [String: Any] { entry.attributes.merge(attributes) { $1 } }
                }
                if let minus = diff["-"] as? [String: Any], let removed = minus["a"] as? [String] {
                    removed.forEach { entry.attributes.removeValue(forKey: $0) }
                }
                raw[id] = entry
                if let old, old != entry.state { changedStates.append((id, old)) }
            }
        }
        if let removed = event["r"] as? [String] {
            removed.forEach { raw.removeValue(forKey: $0) }
        }

        let shown = Defaults[.homeAssistantEntities]
        let next = shown.compactMap { id in raw[id].map { Self.makeEntity(id: id, state: $0.state, attributes: $0.attributes) } }
        if next != entities {
            withAnimation(.smooth(duration: 0.25)) { entities = next }
        }

        let alerting = Set(Defaults[.homeAssistantAlertEntities])
        for change in changedStates where alerting.contains(change.id) {
            guard let current = raw[change.id],
                  current.state != "unavailable", current.state != "unknown",
                  change.old != "unavailable", change.old != "unknown"
            else { continue }
            let entity = Self.makeEntity(id: change.id, state: current.state, attributes: current.attributes)
            show(HAAlert(title: entity.name, message: entity.stateText, icon: entity.icon,
                         color: entity.isActive ? entity.accent : .white))
        }
    }

    private func show(_ next: HAAlert) {
        alert = next
        alertTask?.cancel()
        alertTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            self?.alert = nil
        }
    }

    static func makeEntity(id: String, state: String, attributes: [String: Any]) -> HAEntity {
        let domain = String(id.split(separator: ".").first ?? "")
        let deviceClass = attributes["device_class"] as? String
        let on = state == "on"
        let modes = attributes["supported_color_modes"] as? [String] ?? []
        let dimmable = domain == "light" && !modes.isEmpty && modes != ["onoff"]
        var color: Color?
        if let rgb = attributes["rgb_color"] as? [Double], rgb.count == 3 {
            color = Color(red: rgb[0] / 255, green: rgb[1] / 255, blue: rgb[2] / 255)
        } else if let rgb = attributes["rgb_color"] as? [Int], rgb.count == 3 {
            color = Color(red: Double(rgb[0]) / 255, green: Double(rgb[1]) / 255, blue: Double(rgb[2]) / 255)
        }
        let brightness = (attributes["brightness"] as? Double).map { $0 / 255 }
            ?? (attributes["brightness"] as? Int).map { Double($0) / 255 }
        let supportsColor = !Set(modes).isDisjoint(with: ["hs", "rgb", "rgbw", "rgbww", "xy"])
        var kelvinRange: ClosedRange<Double>?
        if supportsColor || modes.contains("color_temp") {
            let low = attributes["min_color_temp_kelvin"] as? Double ?? 2000
            let high = attributes["max_color_temp_kelvin"] as? Double ?? 6500
            if low < high { kelvinRange = low...high }
        }
        let showsWhite = attributes["color_mode"] as? String == "color_temp"
        return HAEntity(
            id: id,
            state: state,
            name: (attributes["friendly_name"] as? String) ?? id,
            icon: (attributes["icon"] as? String) ?? HADefaults.icon(domain: domain, deviceClass: deviceClass, on: on),
            deviceClass: deviceClass,
            unit: attributes["unit_of_measurement"] as? String,
            brightness: on ? brightness : nil,
            isDimmable: dimmable,
            color: color,
            supportsColor: supportsColor,
            kelvinRange: kelvinRange,
            hue: on && !showsWhite ? (attributes["hs_color"] as? [Double])?.first : nil,
            kelvin: on && showsWhite ? attributes["color_temp_kelvin"] as? Double : nil
        )
    }

    // MARK: Messaging

    private func nextMessageID() -> Int {
        nextID += 1
        return nextID
    }

    private func callService(domain: String, service: String, entityID: String, data: [String: Any] = [:]) {
        Task {
            do {
                var payload: [String: Any] = [
                    "type": "call_service", "domain": domain, "service": service,
                    "target": ["entity_id": entityID],
                ]
                if !data.isEmpty { payload["service_data"] = data }
                _ = try await request(payload)
            } catch {
                errorMessage = (error as? LocalizedError)?.errorDescription ?? "Home Assistant didn't respond."
            }
        }
    }

    private func request(_ payload: [String: Any]) async throws -> Any? {
        guard let socket, isConnected else { throw HomeAssistantError.disconnected }
        let id = nextMessageID()
        var message = payload
        message["id"] = id
        return try await withCheckedThrowingContinuation { continuation in
            pending[id] = continuation
            Task {
                do { try await send(message, on: socket) } catch {
                    pending.removeValue(forKey: id)?.resume(throwing: error)
                }
            }
        }
    }

    private func failPending() {
        let waiting = pending
        pending = [:]
        waiting.values.forEach { $0.resume(throwing: HomeAssistantError.disconnected) }
    }

    private func send(_ object: [String: Any], on task: URLSessionWebSocketTask) async throws {
        let data = try JSONSerialization.data(withJSONObject: object)
        try await task.send(.string(String(decoding: data, as: UTF8.self)))
    }

    private func receiveJSON(_ task: URLSessionWebSocketTask) async throws -> [String: Any] {
        let message = try await task.receive()
        let data: Data
        switch message {
        case .string(let text): data = Data(text.utf8)
        case .data(let bytes): data = bytes
        @unknown default: return [:]
        }
        return (try JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }
}
