//
//  OpenCodeLimitsWidgetPageView.swift
//  InterestingNotch
//
//  OpenCode Go usage page. Deliberately mirrors the System Monitor page's
//  scheme and sizing (ring gauges, same padding, same accent lerp, same
//  centered footer) so it reads as part of the same widget family.
//

import Defaults
import SwiftUI

struct OpenCodeLimitsWidgetPageView: View {
    @ObservedObject var widget: Widget

    // Subtle track behind each ring (matches System Monitor).
    private let track = Color.white.opacity(0.08)

    private struct MetricDescriptor: Identifiable {
        let id: String
        let title: String
        let usagePercent: Int
        let caption: String?          // e.g. "reset in 4h 12m"
        let usedLabel: String?        // e.g. "4.3 / $12"
        var usedDollars: Double?      // for the footer total
    }

    private var model: OpenCodeLimitsWidgetModel? {
        widget.interactiveRuntime as? OpenCodeLimitsWidgetModel
    }

    private var snapshot: OpenCodeLimitsSnapshot? {
        model?.snapshot
    }

    private var metrics: [MetricDescriptor] {
        guard let snapshot else { return [] }

        var items: [MetricDescriptor] = []
        if let rolling = snapshot.rolling {
            items.append(
                MetricDescriptor(
                    id: "rolling",
                    title: "5h",
                    usagePercent: rolling.usagePercent,
                    caption: resetText(rolling.resetInSec),
                    usedLabel: rolling.usedSummary,
                    usedDollars: rolling.usedDollars
                )
            )
        }
        if Defaults[.openCodeLimitsShowWeekly], let weekly = snapshot.weekly {
            items.append(
                MetricDescriptor(
                    id: "weekly",
                    title: "Weekly",
                    usagePercent: weekly.usagePercent,
                    caption: resetText(weekly.resetInSec),
                    usedLabel: weekly.usedSummary,
                    usedDollars: weekly.usedDollars
                )
            )
        }
        if Defaults[.openCodeLimitsShowMonthly], let monthly = snapshot.monthly {
            items.append(
                MetricDescriptor(
                    id: "monthly",
                    title: "Monthly",
                    usagePercent: monthly.usagePercent,
                    caption: resetText(monthly.resetInSec),
                    usedLabel: monthly.usedSummary,
                    usedDollars: monthly.usedDollars
                )
            )
        }
        return items
    }

    var body: some View {
        GeometryReader { geometry in
            contentColumn(availableHeight: geometry.size.height)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func contentColumn(availableHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if metrics.isEmpty {
                emptyState
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // Signature: ring gauges spread evenly across the full width —
                // identical scheme to System Monitor.
                HStack(spacing: 0) {
                    ForEach(metrics) { metric in
                        ringGauge(metric)
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(maxHeight: .infinity)

                footer
                    .padding(.top, 10)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - Ring gauge (signature element, mirrors System Monitor)

    private func ringGauge(_ metric: MetricDescriptor) -> some View {
        let fraction = min(max(CGFloat(metric.usagePercent) / 100.0, 0), 1)
        let color = accentColor(for: metric.usagePercent)
        let gradient = AngularGradient(
            gradient: Gradient(colors: [color.opacity(0.55), color]),
            center: .center,
            startAngle: .degrees(-90),
            endAngle: .degrees(-90 + 360 * fraction)
        )

        return VStack(spacing: 7) {
            ZStack {
                Circle()
                    .stroke(track, lineWidth: 6)

                Circle()
                    .trim(from: 0, to: CGFloat(fraction))
                    .stroke(gradient, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: color.opacity(0.45), radius: 4, x: 0, y: 0)
                    .animation(.spring(response: 0.55, dampingFraction: 0.8), value: fraction)

                VStack(spacing: 0) {
                    Text("\(metric.usagePercent)%")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .padding(.horizontal, 4)
                }
            }
            .frame(width: 64, height: 64)

            Text(metric.title)
                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.4))
                .textCase(.uppercase)
                .tracking(1.2)

            if let caption = metric.caption {
                Text(caption)
                    .font(.system(size: 8.5, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.32))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
    }

    // MARK: - Footer (mirrors System Monitor's centered footer)

    private var footer: some View {
        HStack(spacing: 5) {
            Image(systemName: "chart.bar.fill")
                .font(.system(size: 10, weight: .medium))
            Text(footerText)
                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
        }
        .foregroundStyle(.white.opacity(0.38))
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private var footerText: String {
        let used = metrics.compactMap(\.usedDollars).reduce(0, +)
        let windows = metrics.count
        guard used > 0 else { return windows == 0 ? "No usage data" : "OpenCode Go" }
        return String(format: "$%.1f spent across %d window(s)", used, windows)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "chart.bar.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white.opacity(0.4))
            Text("No usage data")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
            Text("OpenCode Go usage is not available right now.")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.5))
        }
        .multilineTextAlignment(.center)
    }

    // MARK: - Shared value logic (mirrors System Monitor)

    private func resetText(_ resetInSec: Int) -> String {
        "reset \(OpenCodeLimitsFormatting.remainingText(resetInSec))"
    }

    /// Warm amber → orange → red as a window approaches its cap.
    private func accentColor(for percent: Int) -> Color {
        let frac = min(max(CGFloat(percent) / 100.0, 0), 1)

        let amber  = (r: 0.98, g: 0.72, b: 0.30)
        let orange = (r: 0.96, g: 0.52, b: 0.20)
        let red    = (r: 0.93, g: 0.30, b: 0.26)

        func lerp(_ from: (r: Double, g: Double, b: Double),
                  _ to: (r: Double, g: Double, b: Double),
                  _ frac2: Double) -> Color {
            Color(red: from.r + (to.r - from.r) * frac2,
                  green: from.g + (to.g - from.g) * frac2,
                  blue: from.b + (to.b - from.b) * frac2)
        }

        if frac < 0.6 {
            return lerp(amber, orange, frac / 0.6)
        } else {
            return lerp(orange, red, (frac - 0.6) / 0.4)
        }
    }
}

enum OpenCodeLimitsFormatting {
    /// Human countdown, e.g. "in 4h 12m" / "in 2d 5h".
    static func remainingText(_ seconds: Int) -> String {
        let secs = max(seconds, 0)
        if secs < 60 { return "\(secs)s" }
        if secs < 3600 { return "\(secs / 60)m" }
        if secs < 86_400 { return "\(secs / 3600)h \(secs % 3600 / 60)m" }
        return "\(secs / 86_400)d \(secs % 86_400 / 3600)h"
    }
}
