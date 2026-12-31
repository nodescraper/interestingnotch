//
//  ColorPickerWidgetPageView.swift
//  InterestingNotch
//
//  Created by Codex on 2026-07-13.
//  Apple-like layout: a plain swatch with the eyedropper on it, the values
//  as a grouped list (click a row to copy), and recent colors on the right.
//

import SwiftUI

struct ColorPickerWidgetPageView: View {
    let widget: Widget

    @ObservedObject var model: ColorPickerWidgetModel

    @State private var copiedFormat: ColorPickerFormat?
    @State private var hoveredFormat: ColorPickerFormat?

    var body: some View {
        // Everything fills the page height, so the margins match the other tabs.
        GeometryReader { geo in
            let height = geo.size.height
            HStack(alignment: .top, spacing: NotchMetrics.gap) {
                swatch(size: height)
                values(height: height)
                savedColors(height: height)
            }
        }
    }

    // MARK: - Swatch

    private func swatch(size: CGFloat) -> some View {
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: NotchMetrics.cardRadius, style: .continuous)
                .fill(model.color.swiftUIColor)
                .overlay(
                    RoundedRectangle(cornerRadius: NotchMetrics.cardRadius, style: .continuous)
                        .strokeBorder(.white.opacity(0.16), lineWidth: 0.5)
                )
                .overlay(alignment: .bottomTrailing) {
                    Button {
                        Task { await model.pickScreenColor() }
                    } label: {
                        Image(systemName: "eyedropper")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 28, height: 28)
                            .background(.ultraThinMaterial, in: Circle())
                            .overlay(Circle().strokeBorder(.white.opacity(0.25), lineWidth: 0.5))
                            .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
                    }
                    .buttonStyle(.plain)
                    .padding(7)
                    .help("Pick a color from the screen")
                }
                .animation(.spring(response: 0.4, dampingFraction: 0.85), value: model.color)
        }
        .frame(width: size, height: size)
    }

    // MARK: - Values (grouped list, like System Settings)

    private func values(height: CGFloat) -> some View {
        let rowHeight = (height - 1) / 3
        return VStack(spacing: 0) {
            valueRow(label: "Hex", value: model.displayHex, format: .hex, height: rowHeight)
            divider
            valueRow(label: "RGB", value: model.color.cssRGBString, format: .rgb, height: rowHeight)
            divider
            valueRow(label: "HSL", value: model.color.cssHSLString, format: .hsl, height: rowHeight)
        }
        .clipShape(RoundedRectangle(cornerRadius: NotchMetrics.cardRadius, style: .continuous))
        .widgetCardBackground()
        .frame(maxWidth: .infinity)
    }

    private var divider: some View {
        Rectangle()
            .fill(.white.opacity(0.08))
            .frame(height: 0.5)
            .padding(.leading, NotchMetrics.cardPadding)
    }

    private func valueRow(label: String, value: String, format: ColorPickerFormat, height rowHeight: CGFloat) -> some View {
        let copied = copiedFormat == format
        let hovered = hoveredFormat == format
        return Button {
            copy(value, format: format)
        } label: {
            HStack(spacing: 10) {
                Text(label)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.5))
                    .frame(width: 34, alignment: .leading)

                Text(value)
                    .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .textSelection(.disabled)

                Spacer(minLength: 6)

                Group {
                    if copied {
                        Label("Copied", systemImage: "checkmark")
                            .labelStyle(.titleAndIcon)
                            .foregroundStyle(.green)
                    } else {
                        Image(systemName: "doc.on.doc")
                            .foregroundStyle(.white.opacity(hovered ? 0.7 : 0.28))
                    }
                }
                .font(.system(size: 11, weight: .semibold))
                .transition(.opacity)
            }
            .padding(.horizontal, NotchMetrics.cardPadding)
            .frame(height: rowHeight)
            .background(hovered ? Color.white.opacity(0.05) : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hoveredFormat = $0 ? format : (hoveredFormat == format ? nil : hoveredFormat) }
        .help("Copy \(label)")
    }

    // MARK: - Recents

    private func savedColors(height: CGFloat) -> some View {
        let dot: CGFloat = 20
        let spacing: CGFloat = 8
        let columns = 3
        let inner = height - 2 * NotchMetrics.cardPadding
        let rows = max(1, Int((inner - 19 + spacing) / (dot + spacing)))
        let capacity = rows * columns
        let width = CGFloat(columns) * dot + CGFloat(columns - 1) * spacing

        return VStack(alignment: .leading, spacing: 8) {
            Text("Recents")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.5))

            if model.recentHistory.isEmpty {
                Text("Picked colors show up here")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.3))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                let entries = Array(model.recentHistory.prefix(capacity))
                LazyVGrid(
                    columns: Array(repeating: GridItem(.fixed(dot), spacing: spacing), count: columns),
                    alignment: .leading,
                    spacing: spacing
                ) {
                    ForEach(entries, id: \.self) { entry in
                        Button {
                            model.restoreHistoryEntry(entry)
                        } label: {
                            if let restored = ColorPickerHistoryStore.restore(entry) {
                                Circle()
                                    .fill(restored.swiftUIColor)
                                    .frame(width: dot, height: dot)
                                    .overlay(Circle().strokeBorder(.white.opacity(0.18), lineWidth: 0.5))
                            }
                        }
                        .buttonStyle(.plain)
                        .help(entry)
                    }
                }
            }
        }
        .frame(width: width, height: inner, alignment: .topLeading)
        .clipped()
        .widgetCard()
    }

    // MARK: - Copy handling

    private func copy(_ string: String, format: ColorPickerFormat) {
        let previous = model.activeFormat
        model.activeFormat = format
        model.copyCurrentColor()
        model.activeFormat = previous

        withAnimation(.easeInOut(duration: 0.15)) { copiedFormat = format }
        Task {
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.2)) {
                    if copiedFormat == format { copiedFormat = nil }
                }
            }
        }
    }
}

#Preview("Color Picker Widget") {
    ColorPickerWidgetPreview()
        .frame(width: 460, height: 150)
        .background(.black)
}

private struct ColorPickerWidgetPreview: View {
    @State private var loaded = false
    private let previewModel = ColorPickerWidgetModel(widgetID: "preview-color-picker")

    var body: some View {
        Group {
            if let widget = previewWidget {
                ColorPickerWidgetPageView(widget: widget, model: previewModel)
            } else {
                Color.black
            }
        }
        .task {
            guard !loaded else { return }
            loaded = true
            previewModel.copyCurrentColor()
        }
    }

    @MainActor
    private var previewWidget: Widget? {
        try? Widget(
            manifest: WidgetManifest(
                schema: 1,
                kind: .interactive,
                id: "color-picker",
                name: "Color Picker",
                author: "Preview",
                source: nil,
                extract: nil,
                render: .init(
                    template: .iconLabel,
                    slots: [
                        "icon": .string("eyedropper.halffull"),
                        "label": .string("Pick colors"),
                        "color": .string("accent"),
                    ]
                ),
                onTap: nil,
                permissions: nil,
                interactive: .init(type: .colorPicker)
            ),
            interactiveRuntime: previewModel,
            lastValue: nil,
            status: .ok
        )
    }
}
