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

    var body: some View {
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
                            HATile(entity: entity, model: model, isTall: rows == 1)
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
                    icon(size: 22, circle: 40)
                    Spacer(minLength: 6)
                    labels(nameSize: 14, stateSize: 12, nameLines: 2)
                }
                .padding(NotchMetrics.cardPadding + 2)
            } else {
                HStack(spacing: 10) {
                    icon(size: 18, circle: 32)
                    labels(nameSize: 12, stateSize: 11, nameLines: 1)
                    Spacer(minLength: 0)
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
