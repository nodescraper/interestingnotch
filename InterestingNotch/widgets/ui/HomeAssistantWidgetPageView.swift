//
//  HomeAssistantWidgetPageView.swift
//  InterestingNotch
//
//  Frosted tiles for the chosen Home Assistant entities, two rows that
//  scroll sideways. Tap a light or switch to toggle it; drag sideways on a
//  dimmable light to set its brightness. Sensors are read-only.
//

import SwiftUI

struct HomeAssistantWidgetPageView: View {
    @ObservedObject var widget: Widget

    var body: some View {
        if let model = widget.interactiveRuntime as? HomeAssistantWidgetModel {
            HomeAssistantTilesView(model: model)
        } else {
            HAMessageView(title: "Home Assistant unavailable", detail: nil)
        }
    }
}

private struct HomeAssistantTilesView: View {
    @ObservedObject var model: HomeAssistantWidgetModel
    /// The light whose color page is open.
    @State private var editingID: String?

    private static let zoom: AnyTransition = .scale(scale: 0.94, anchor: .center).combined(with: .opacity)

    var body: some View {
        ZStack {
            if let light = model.entities.first(where: { $0.id == editingID }) {
                HALightEditor(light: light, model: model) { editingID = nil }
                    .transition(Self.zoom)
            } else {
                tiles
                    .transition(Self.zoom)
            }
        }
        .animation(.smooth(duration: 0.3), value: editingID)
    }

    @ViewBuilder
    private var tiles: some View {
        if !model.entities.isEmpty {
            GeometryReader { geo in
                let count = model.entities.count
                // Fill the page: up to 3 devices in one row of tall tiles,
                // up to 8 in two rows; beyond that, 4 across and scroll.
                let rows = count <= 3 ? 1 : 2
                let columns = min(Int((Double(count) / Double(rows)).rounded(.up)), 4)
                let gap = NotchMetrics.gap
                let rowHeight = (geo.size.height - CGFloat(rows - 1) * gap) / CGFloat(rows)
                let tileWidth = (geo.size.width - CGFloat(columns - 1) * gap) / CGFloat(columns)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHGrid(
                        rows: Array(repeating: GridItem(.fixed(rowHeight), spacing: gap), count: rows),
                        spacing: gap
                    ) {
                        ForEach(model.entities) { entity in
                            HATile(entity: entity, model: model, isTall: rows == 1) { editingID = entity.id }
                                .frame(width: tileWidth, height: rowHeight)
                        }
                    }
                }
                .scrollDisabled(count <= 8)
            }
            .overlay(alignment: .bottomTrailing) {
                if !model.isConnected, let error = model.errorMessage {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(.orange)
                        .padding(6)
                        .background(.black.opacity(0.6), in: Capsule())
                }
            }
        } else if let error = model.errorMessage {
            HAMessageView(title: "Home Assistant", detail: error)
        } else if model.isConnected {
            HAMessageView(title: "No devices yet", detail: "Choose lights, switches and sensors in Settings → Home Assistant.")
        } else {
            HAMessageView(title: "Connecting to Home Assistant…", detail: nil)
        }
    }
}

private struct HATile: View {
    let entity: HAEntity
    let model: HomeAssistantWidgetModel
    /// One row of tiles: icon on top, bigger text below.
    var isTall = false
    /// Opens the light's color page.
    let onEdit: () -> Void

    /// Brightness while dragging, before Home Assistant confirms it.
    @State private var dragBrightness: Double?
    @State private var dragStart: Double = 0

    private var brightness: Double? {
        dragBrightness ?? (entity.isOn ? entity.brightness : nil)
    }

    var body: some View {
        Group {
            if isTall {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top) {
                        icon(size: 22, circle: 40)
                        Spacer(minLength: 0)
                        editButton
                    }
                    Spacer(minLength: 6)
                    labels(nameSize: 14, stateSize: 12, nameLines: 2)
                }
                .padding(NotchMetrics.cardPadding + 2)
            } else {
                HStack(spacing: 10) {
                    icon(size: 18, circle: 32)
                    labels(nameSize: 12, stateSize: 11, nameLines: 1)
                    Spacer(minLength: 0)
                    editButton
                }
                .padding(.horizontal, NotchMetrics.cardPadding)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    WidgetCardBackground(radius: 14)
                    // Brightness fill, like Control Center's sliders.
                    if entity.isDimmable, let brightness {
                        Rectangle()
                            .fill(entity.accent.opacity(0.22))
                            .frame(width: geo.size.width * brightness)
                    } else if entity.isActive {
                        Rectangle().fill(entity.accent.opacity(0.14))
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .gesture(brightnessDrag(width: geo.size.width), including: entity.isDimmable ? .all : .none)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onTapGesture {
            guard entity.isToggleable, !entity.isUnavailable else { return }
            model.toggle(entity)
        }
        .help(entity.id)
        .animation(.smooth(duration: 0.2), value: entity)
    }

    @ViewBuilder
    private var editButton: some View {
        if entity.hasColorControls, !entity.isUnavailable {
            Button(action: onEdit) {
                MDIIcon(name: "mdi:palette", size: 14)
                    .foregroundStyle(.white.opacity(0.75))
                    .frame(width: 26, height: 26)
                    .background(Color.white.opacity(0.1), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("Color and white tone")
        }
    }

    private func icon(size: CGFloat, circle: CGFloat) -> some View {
        ZStack {
            Circle().fill(entity.isActive ? entity.accent.opacity(0.25) : Color.white.opacity(0.08))
            MDIIcon(name: entity.icon, size: size)
                .foregroundStyle(entity.isActive ? entity.accent : .white.opacity(entity.isUnavailable ? 0.3 : 0.75))
        }
        .frame(width: circle, height: circle)
    }

    private func labels(nameSize: CGFloat, stateSize: CGFloat, nameLines: Int) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(entity.name)
                .font(.system(size: nameSize, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(entity.isUnavailable ? 0.45 : 0.95))
                .lineLimit(nameLines)
                .minimumScaleFactor(0.85)
            Text(dragBrightness.map { "\(Int(($0 * 100).rounded()))%" } ?? entity.stateText)
                .font(.system(size: stateSize, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(entity.isActive ? entity.accent.opacity(0.9) : .white.opacity(0.5))
                .lineLimit(1)
                .contentTransition(.numericText())
        }
    }

    private func brightnessDrag(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                if dragBrightness == nil { dragStart = entity.isOn ? (entity.brightness ?? 1) : 0 }
                dragBrightness = min(max(dragStart + value.translation.width / max(width, 1), 0), 1)
            }
            .onEnded { _ in
                if let dragBrightness { model.setBrightness(entity, to: dragBrightness) }
                // Keep the dragged value until Home Assistant reports back.
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(1.2))
                    dragBrightness = nil
                }
            }
    }
}

// MARK: - Light color page

/// Presets plus sliders for brightness, color and white tone. Only what the
/// light supports is shown.
private struct HALightEditor: View {
    let light: HAEntity
    let model: HomeAssistantWidgetModel
    let onBack: () -> Void

    private static let hues: [Double] = [0, 30, 120, 190, 240, 285, 330]

    var body: some View {
        VStack(alignment: .leading, spacing: NotchMetrics.gap) {
            header
            VStack(spacing: 0) {
                if light.isDimmable {
                    row("mdi:brightness-6") {
                        HASlider(value: light.isOn ? light.brightness ?? 1 : 0,
                                 colors: [.white.opacity(0.12), light.color ?? .white]) {
                            model.setBrightness(light, to: $0)
                        }
                    }
                }
                if light.supportsColor {
                    row("mdi:palette") {
                        HASlider(value: light.hue.map { $0 / 360 },
                                 colors: (0...12).map { Color(hue: Double($0) / 12, saturation: 0.9, brightness: 1) }) {
                            model.setColor(light, hue: $0 * 360)
                        }
                    }
                }
                if let range = light.kelvinRange {
                    row("mdi:thermometer") {
                        HASlider(value: light.kelvin.map { ($0 - range.lowerBound) / (range.upperBound - range.lowerBound) },
                                 colors: [Self.warm, .white, Self.cool]) {
                            model.setKelvin(light, to: range.lowerBound + $0 * (range.upperBound - range.lowerBound))
                        }
                    }
                }
            }
            .padding(.horizontal, NotchMetrics.cardPadding)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .widgetCardBackground(radius: 14)
        }
    }

    private static let warm = Color(red: 1.0, green: 0.66, blue: 0.34)
    private static let cool = Color(red: 0.72, green: 0.84, blue: 1.0)

    private var header: some View {
        HStack(spacing: 6) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(width: 22, height: 22)
                    .background(Color.white.opacity(0.08), in: Circle())
            }
            .buttonStyle(.plain)
            .help("All devices")
            Text(light.name)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
            Text(light.stateText)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.45))
                .lineLimit(1)
                .fixedSize()
            Spacer(minLength: 8)
            if let range = light.kelvinRange {
                swatch(Self.warm, help: "Warm white") { model.setKelvin(light, to: max(2700, range.lowerBound)) }
                swatch(.white, help: "Neutral white") { model.setKelvin(light, to: min(max(4000, range.lowerBound), range.upperBound)) }
                swatch(Self.cool, help: "Cool white") { model.setKelvin(light, to: min(6500, range.upperBound)) }
            }
            if light.supportsColor {
                Color.white.opacity(0.15).frame(width: 1, height: 14).padding(.horizontal, 2)
                ForEach(Self.hues, id: \.self) { hue in
                    swatch(Color(hue: hue / 360, saturation: 0.9, brightness: 1), help: "Color") {
                        model.setColor(light, hue: hue)
                    }
                }
            }
            Button { model.toggle(light) } label: {
                Image(systemName: "power")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(light.isOn ? .black : .white.opacity(0.7))
                    .frame(width: 22, height: 22)
                    .background(light.isOn ? light.accent : Color.white.opacity(0.08), in: Circle())
            }
            .buttonStyle(.plain)
            .padding(.leading, 4)
            .help(light.isOn ? "Turn off" : "Turn on")
        }
    }

    private func swatch(_ color: Color, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Circle().fill(color)
                .overlay(Circle().strokeBorder(.white.opacity(0.25), lineWidth: 1))
                .frame(width: 18, height: 18)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func row(_ icon: String, @ViewBuilder slider: () -> some View) -> some View {
        HStack(spacing: 10) {
            MDIIcon(name: icon, size: 15)
                .foregroundStyle(.white.opacity(0.6))
            slider()
        }
        .frame(maxHeight: .infinity)
    }
}

/// A gradient track with a round knob. Sends while dragging (at most five
/// times a second) and once more on release. No knob while `value` is nil.
private struct HASlider: View {
    let value: Double?
    let colors: [Color]
    let onChange: (Double) -> Void

    /// Where the knob was dragged, until Home Assistant reports back.
    @State private var draft: Double?
    @State private var lastSent = Date.distantPast
    @State private var resetTask: Task<Void, Never>?

    private let knob: CGFloat = 16

    var body: some View {
        GeometryReader { geo in
            let travel = max(geo.size.width - knob, 1)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                    .frame(height: 10)
                if let position = draft ?? value {
                    Circle().fill(.white)
                        .overlay(Circle().strokeBorder(.black.opacity(0.25), lineWidth: 1))
                        .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                        .frame(width: knob, height: knob)
                        .offset(x: travel * min(max(position, 0), 1))
                }
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        resetTask?.cancel()
                        let next = min(max((drag.location.x - knob / 2) / travel, 0), 1)
                        draft = next
                        if Date().timeIntervalSince(lastSent) > 0.2 {
                            lastSent = Date()
                            onChange(next)
                        }
                    }
                    .onEnded { _ in
                        if let draft { onChange(draft) }
                        resetTask = Task { @MainActor in
                            try? await Task.sleep(for: .seconds(1.5))
                            guard !Task.isCancelled else { return }
                            draft = nil
                        }
                    }
            )
        }
        .frame(height: 20)
    }
}

private struct HAMessageView: View {
    let title: String
    let detail: String?

    var body: some View {
        VStack(spacing: 6) {
            MDIIcon(name: "mdi:home-assistant", size: 24)
                .foregroundStyle(Color(red: 0.25, green: 0.68, blue: 0.95))
            Text(title)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
            if let detail {
                Text(detail)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.5))
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
