//
//  SystemMonitorWidgetPageView.swift
//  boringNotch
//
//  Created by Codex on 2026-07-13.
//  Column layout: CPU, RAM and Disk side by side, each with a
//  header, a large value and dot-style meters.
//

import SwiftUI

struct SystemMonitorWidgetPageView: View {
    @ObservedObject var widget: Widget

    private var snapshot: SystemMonitorSnapshot? {
        SystemMonitorSnapshot(widgetValue: widget.lastValue)
    }

    // Per-metric accents.
    private static let cpuColor = Color(red: 0.58, green: 0.60, blue: 1.00)
    private static let ramColor = Color(red: 0.52, green: 0.92, blue: 0.76)
    private static let diskColor = Color(red: 0.98, green: 0.74, blue: 0.34)

    private static let warnColor = Color(red: 0.98, green: 0.62, blue: 0.25)
    private static let critColor = Color(red: 0.95, green: 0.34, blue: 0.30)

    var body: some View {
        HStack(alignment: .top, spacing: NotchMetrics.gap) {
            cpuColumn
            ramColumn
            diskColumn
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - Columns

    private var cpuColumn: some View {
        let value = snapshot?.cpuPercent
        return MetricColumn(
            title: "CPU",
            symbol: "cpu",
            color: Self.cpuColor,
            status: cpuStatus(value),
            value: value.map { "\(Int($0.rounded()))" } ?? "--",
            unit: "%"
        ) {
            VStack(alignment: .leading, spacing: 6) {
                DetailRow(label: "User", value: percentText(snapshot?.cpuUserPercent))
                DetailRow(label: "System", value: percentText(snapshot?.cpuSystemPercent))
                DotHistoryGraph(values: snapshot?.cpuHistory ?? [], maxValue: 100, color: Self.cpuColor)
            }
        }
    }

    private var ramColumn: some View {
        let used = snapshot?.memoryUsedBytes
        let total = snapshot?.memoryTotalBytes
        let available = snapshot?.memoryAvailableBytes
        return MetricColumn(
            title: "RAM",
            symbol: "memorychip",
            color: Self.ramColor,
            status: ramStatus,
            value: snapshot.map { "\(Int($0.memoryPercent.rounded()))" } ?? "--",
            unit: "%"
        ) {
            VStack(alignment: .leading, spacing: 4) {
                DetailRow(label: "Used", value: bytesText(used))
                SegmentedDotBar(fraction: fraction(used, of: total), color: Self.ramColor)
                DetailRow(label: "Available", value: bytesText(available))
                    .padding(.top, 2)
                SegmentedDotBar(fraction: fraction(available, of: total), color: Self.ramColor.opacity(0.7))
            }
        }
    }

    private var diskColumn: some View {
        let used = snapshot?.diskUsedBytes
        let total = snapshot?.diskTotalBytes
        let free = snapshot?.diskFreeBytes
        return MetricColumn(
            title: "Disk",
            symbol: "internaldrive",
            color: Self.diskColor,
            status: diskStatus(free: free, total: total),
            value: snapshot?.diskPercent.map { "\(Int($0.rounded()))" } ?? "--",
            unit: "%"
        ) {
            VStack(alignment: .leading, spacing: 4) {
                DetailRow(label: "Used", value: bytesText(used))
                SegmentedDotBar(fraction: fraction(used, of: total), color: Self.diskColor)
                DetailRow(label: "Free", value: bytesText(free))
                    .padding(.top, 2)
                SegmentedDotBar(fraction: fraction(free, of: total), color: Self.diskColor.opacity(0.7))
            }
        }
    }

    // MARK: - Status

    private func cpuStatus(_ value: Double?) -> MetricStatus {
        guard let value else { return MetricStatus(text: "--", color: .white.opacity(0.4)) }
        if value >= 85 { return MetricStatus(text: "High", color: Self.critColor) }
        if value >= 50 { return MetricStatus(text: "Busy", color: Self.warnColor) }
        return MetricStatus(text: "Normal", color: .white.opacity(0.75))
    }

    private var ramStatus: MetricStatus {
        switch snapshot?.memoryPressure {
        case .critical?: return MetricStatus(text: "Critical", color: Self.critColor)
        case .warning?: return MetricStatus(text: "Pressure", color: Self.warnColor)
        case .normal?: return MetricStatus(text: "Normal", color: .white.opacity(0.75))
        case nil: return MetricStatus(text: "--", color: .white.opacity(0.4))
        }
    }

    private func diskStatus(free: Double?, total: Double?) -> MetricStatus {
        guard let free, let total, total > 0 else {
            return MetricStatus(text: "--", color: .white.opacity(0.4))
        }
        let freeShare = free / total
        if freeShare < 0.1 { return MetricStatus(text: "Almost full", color: Self.critColor) }
        if freeShare < 0.2 { return MetricStatus(text: "Low space", color: Self.warnColor) }
        return MetricStatus(text: "Healthy", color: .white.opacity(0.75))
    }

    // MARK: - Formatting

    private func fraction(_ part: Double?, of total: Double?) -> Double {
        guard let part, let total, total > 0 else { return 0 }
        return min(max(part / total, 0), 1)
    }

    private func percentText(_ value: Double?) -> String {
        value.map { "\(Int($0.rounded()))%" } ?? "--"
    }

    private func bytesText(_ value: Double?) -> String {
        value.map { SystemMonitorFormatting.byteString(UInt64(max($0, 0))) } ?? "--"
    }
}

// MARK: - Building blocks

private struct MetricStatus {
    let text: String
    let color: Color
}

/// One column: icon + title and status, a large value, then metric details.
private struct MetricColumn<Details: View>: View {
    let title: String
    let symbol: String
    let color: Color
    let status: MetricStatus
    let value: String
    let unit: String
    @ViewBuilder let details: () -> Details

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                Spacer(minLength: 4)
                Text(status.text)
                    .font(.system(size: 9.5, weight: .medium, design: .rounded))
                    .foregroundStyle(status.color)
            }
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.7)

            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(value)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text(unit)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .animation(.smooth, value: value)

            details()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetCard()
    }
}

private struct DetailRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(spacing: 4) {
            Text(label)
                .foregroundStyle(.white.opacity(0.55))
            Spacer(minLength: 4)
            Text(value)
                .foregroundStyle(.white.opacity(0.9))
                .monospacedDigit()
        }
        .font(.system(size: 10, weight: .medium, design: .rounded))
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

/// Row of small rounded segments; lit from the left by `fraction`.
private struct SegmentedDotBar: View {
    let fraction: Double
    let color: Color
    var segments = 14

    var body: some View {
        let lit = Int((fraction * Double(segments)).rounded())
        HStack(spacing: 2) {
            ForEach(0..<segments, id: \.self) { index in
                Capsule()
                    .fill(index < lit ? color : Color.white.opacity(0.08))
                    .frame(height: 6)
            }
        }
        .animation(.smooth, value: lit)
    }
}

/// Dot-matrix history: one column per sample (newest on the right), lit from
/// the bottom up to the sample's level, fading toward the bottom edge.
private struct DotHistoryGraph: View {
    let values: [Double]
    let maxValue: Double
    let color: Color
    var columns = 24
    var rows = 5

    var body: some View {
        Canvas { context, size in
            let spacing: CGFloat = 2
            let dot = min(
                (size.width - spacing * CGFloat(columns - 1)) / CGFloat(columns),
                (size.height - spacing * CGFloat(rows - 1)) / CGFloat(rows)
            )
            guard dot > 0 else { return }

            // Right-align the newest samples; pad older slots with empty columns.
            let recent = Array(values.suffix(columns))
            let offset = columns - recent.count

            for column in 0..<columns {
                let sampleIndex = column - offset
                let level: Int = {
                    guard sampleIndex >= 0, maxValue > 0 else { return 0 }
                    let share = min(max(recent[sampleIndex] / maxValue, 0), 1)
                    // Any non-zero activity lights at least one dot.
                    return share > 0 ? max(1, Int((share * Double(rows)).rounded())) : 0
                }()

                for row in 0..<rows {
                    // row 0 is the bottom.
                    let x = CGFloat(column) * (dot + spacing)
                    let y = size.height - CGFloat(row + 1) * dot - CGFloat(row) * spacing
                    let rect = CGRect(x: x, y: y, width: dot, height: dot)
                    let isLit = row < level
                    context.fill(
                        Path(roundedRect: rect, cornerRadius: dot * 0.3),
                        with: .color(isLit ? color : Color.white.opacity(0.07))
                    )
                }
            }
        }
        .frame(height: 30)
        .mask {
            LinearGradient(
                colors: [.white, .white, .white.opacity(0.35)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }
}

#Preview("System Monitor Widget") {
    SystemMonitorWidgetPreviewHost()
        .frame(width: 600, height: 150)
        .background(.black)
}

private struct SystemMonitorWidgetPreviewHost: View {
    var body: some View {
        if let widget = previewWidget {
            SystemMonitorWidgetPageView(widget: widget)
        }
    }

    @MainActor
    private var previewWidget: Widget? {
        try? Widget(
            manifest: WidgetManifest(
                schema: 1,
                kind: .data,
                id: "system-monitor",
                name: "System Monitor",
                author: "Preview",
                source: .init(
                    type: .framework,
                    run: nil,
                    url: nil,
                    method: nil,
                    headers: nil,
                    api: "system-monitor",
                    interval: 3,
                    timeout: nil,
                    cwd: nil,
                    env: nil
                ),
                extract: .init(method: .jsonPath, pattern: nil, path: "$", table: nil),
                render: .init(
                    template: .text,
                    slots: [
                        "icon": .string("cpu"),
                        "label": .string("System Monitor"),
                        "color": .string("accent"),
                    ]
                ),
                onTap: nil,
                permissions: nil,
                interactive: nil
            ),
            lastValue: previewSnapshot.widgetValue,
            status: .ok
        )
    }
}

private var previewSnapshot: SystemMonitorSnapshot {
    var snapshot = SystemMonitorSnapshot(
        cpuPercent: 27,
        memoryPercent: 69,
        diskPercent: 44,
        temperatureCelsius: 56,
        uptimeText: "3h 42m",
        loadAverageText: "1.02 0.96 0.88",
        networkBytesPerSec: 1_340_000,
        networkPeakBytesPerSec: 2_000_000
    )
    snapshot.cpuUserPercent = 19
    snapshot.cpuSystemPercent = 8
    snapshot.cpuHistory = (0..<24).map { 10 + 30 * abs(sin(Double($0) / 3)) }
    snapshot.memoryUsedBytes = 11 * 1_073_741_824
    snapshot.memoryTotalBytes = 16 * 1_073_741_824
    snapshot.memoryPressure = .normal
    snapshot.diskUsedBytes = 220 * 1_073_741_824
    snapshot.diskTotalBytes = 494 * 1_073_741_824
    snapshot.networkDownBytesPerSec = 1_200_000
    snapshot.networkUpBytesPerSec = 140_000
    snapshot.networkHistory = (0..<24).map { 400_000 + 900_000 * abs(cos(Double($0) / 4)) }
    return snapshot
}
