//
//  BambuddyWidgetPageView.swift
//  InterestingNotch
//
//  One card per printer, side by side: state, progress, file, time left and
//  layers while printing; temperatures otherwise; faults in red.
//

import SwiftUI

struct BambuddyWidgetPageView: View {
    @ObservedObject var widget: Widget

    var body: some View {
        if let model = widget.interactiveRuntime as? BambuddyWidgetModel {
            BambuddyPrintersView(model: model)
        } else {
            BambuddyMessageView(symbol: "exclamationmark.triangle", title: "Bambuddy unavailable", detail: nil)
        }
    }
}

private struct BambuddyPrintersView: View {
    @ObservedObject var model: BambuddyWidgetModel

    var body: some View {
        if let printers = model.snapshot?.printers, !printers.isEmpty {
            VStack(spacing: NotchMetrics.gap) {
                HStack(spacing: NotchMetrics.gap) {
                    ForEach(printers) { printer in
                        BambuddyPrinterCard(printer: printer)
                    }
                }
                .frame(maxHeight: .infinity)
                if let error = model.errorMessage {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(.orange.opacity(0.85))
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error = model.errorMessage {
            BambuddyMessageView(symbol: "printer.dotmatrix", title: "Bambuddy", detail: error)
        } else {
            BambuddyMessageView(symbol: "printer.dotmatrix", title: "Connecting to Bambuddy…", detail: nil)
        }
    }
}

private struct BambuddyPrinterCard: View {
    let printer: BambuddyPrinter

    private var phase: BambuddyPhase { printer.phase }
    private var accent: Color { printer.hasError ? .red : phase.color }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            header
            Spacer(minLength: 0)
            headline
            if phase.isActive || phase == .finished {
                progressBar
            }
            Spacer(minLength: 0)
            detail
        }
        .padding(NotchMetrics.cardPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetCardBackground()
        .overlay(
            RoundedRectangle(cornerRadius: NotchMetrics.cardRadius, style: .continuous)
                .strokeBorder(printer.needsAttention ? accent.opacity(0.55) : .clear, lineWidth: 1)
        )
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: printer)
    }

    private var header: some View {
        HStack(spacing: 6) {
            ZStack {
                Circle().fill(accent.opacity(0.18))
                Image(systemName: printer.hasError ? "exclamationmark.triangle.fill" : phase.symbol)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(accent)
            }
            .frame(width: 20, height: 20)
            VStack(alignment: .leading, spacing: 0) {
                Text(printer.name)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                if let model = printer.model {
                    Text(model)
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.4))
                }
            }
            .lineLimit(1)
        }
    }

    @ViewBuilder
    private var headline: some View {
        if phase.isActive {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(Int(printer.progress))%")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
                if phase != .printing {
                    Text(phase.label)
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(accent)
                }
            }
        } else {
            Text(phase.label)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(phase == .idle ? .white.opacity(0.75) : accent)
        }
    }

    private var progressBar: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.1))
                Capsule()
                    .fill(accent)
                    .frame(width: proxy.size.width * (phase == .finished ? 1 : printer.progress / 100))
            }
        }
        .frame(height: 4)
    }

    @ViewBuilder
    private var detail: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let error = printer.errors.first {
                Text(error)
                    .foregroundStyle(.red.opacity(0.9))
                    .lineLimit(2)
            } else {
                if let file = printer.fileName, phase.isActive || phase == .finished || phase == .failed {
                    Text(file)
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                if phase.isActive {
                    HStack(spacing: 6) {
                        if let minutes = printer.remainingMinutes {
                            Label(BambuddyFormatting.minutes(minutes), systemImage: "clock")
                        }
                        if let layer = printer.layer, let total = printer.totalLayers, total > 0 {
                            Label("\(layer)/\(total)", systemImage: "square.stack.3d.up")
                        }
                    }
                    .foregroundStyle(.white.opacity(0.5))
                } else if printer.awaitingPlateClear {
                    Label("Clear the plate", systemImage: "rectangle.dashed")
                        .foregroundStyle(.yellow.opacity(0.85))
                } else if phase != .offline {
                    temperatures
                }
            }
        }
        .font(.system(size: 9.5, weight: .medium, design: .rounded))
        .monospacedDigit()
        .labelStyle(BambuddyCompactLabelStyle())
    }

    private var temperatures: some View {
        HStack(spacing: 6) {
            if let nozzle = printer.nozzle {
                Label("\(Int(nozzle.rounded()))°", systemImage: "flame")
            }
            if let bed = printer.bed {
                Label("\(Int(bed.rounded()))°", systemImage: "square.3.layers.3d.bottom.filled")
            }
        }
        .foregroundStyle(.white.opacity(0.5))
    }
}

private struct BambuddyCompactLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon.font(.system(size: 8.5, weight: .semibold))
            configuration.title
        }
        .lineLimit(1)
    }
}

private struct BambuddyMessageView: View {
    let symbol: String
    let title: String
    let detail: String?

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white.opacity(0.4))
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
