//
//  OpenChamberStatusWidgetPageView.swift
//  InterestingNotch
//
//  OpenChamber status page, plus the small animated pieces shared with the
//  closed-notch activity: provider logo, thinking dots, tool spinner,
//  breathing "needs you" glyph and a one-shot "done" check.
//

import SwiftUI

// MARK: - Shared pieces

/// Provider logo bundled from OpenChamber, tinted like the other notch glyphs.
/// Falls back to the state glyph when the provider has no logo.
struct OpenChamberProviderMark: View {
    let assetName: String?
    let headline: OpenChamberStatusSnapshot.Headline
    var size: CGFloat

    var body: some View {
        Group {
            if let assetName {
                Image(assetName)
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(tint)
            } else {
                OpenChamberStateGlyph(headline: headline, size: size)
            }
        }
        .frame(width: size, height: size)
    }

    /// White normally; the state color only when it needs attention.
    private var tint: Color {
        switch headline {
        case .waiting, .error: headline.color
        default: .white
        }
    }
}

/// The live activity as the main icon, with the provider logo as a small
/// badge in its bottom-right corner. When nothing is running (done, idle),
/// the provider logo stands alone.
struct OpenChamberBadgedProviderMark: View {
    let assetName: String?
    let headline: OpenChamberStatusSnapshot.Headline
    var size: CGFloat

    var body: some View {
        Group {
            if showsActivity {
                OpenChamberStateGlyph(headline: headline, size: size)
                    .overlay(alignment: .bottomTrailing) {
                        if let assetName {
                            let badge = size * 0.46
                            Image(assetName)
                                .renderingMode(.template)
                                .resizable()
                                .scaledToFit()
                                .foregroundStyle(.white)
                                .frame(width: badge * 0.68, height: badge * 0.68)
                                .frame(width: badge, height: badge)
                                .background(Circle().fill(Color(white: 0.16)))
                                .overlay(Circle().stroke(Color.black, lineWidth: 1.5))
                                .offset(x: badge * 0.45, y: badge * 0.45)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
            } else if assetName != nil {
                OpenChamberProviderMark(assetName: assetName, headline: headline, size: size)
            } else {
                OpenChamberStateGlyph(headline: headline, size: size)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: headline)
    }

    private var showsActivity: Bool {
        switch headline {
        case .thinking, .tool, .waiting, .error: true
        case .finished, .idle, .offline: false
        }
    }
}

/// The animated state indicator.
struct OpenChamberStateGlyph: View {
    let headline: OpenChamberStatusSnapshot.Headline
    var size: CGFloat

    var body: some View {
        Group {
            switch headline {
            case .thinking:
                OpenChamberThinkingDots(color: headline.color)
            case .tool(let name):
                OpenChamberToolSpinner(symbol: OpenChamberToolSymbol.symbol(for: name), color: headline.color)
            case .waiting:
                OpenChamberBreathingSymbol(symbol: "hand.raised.fill", color: headline.color)
            case .finished:
                OpenChamberDoneCheck(color: headline.color)
            case .error:
                Image(systemName: "exclamationmark.triangle.fill")
                    .resizable().scaledToFit()
                    .foregroundStyle(headline.color)
            case .idle:
                Image(systemName: "moon.zzz.fill")
                    .resizable().scaledToFit()
                    .foregroundStyle(headline.color)
            case .offline:
                Image(systemName: "circle.dashed")
                    .resizable().scaledToFit()
                    .foregroundStyle(headline.color)
            }
        }
        .frame(width: size, height: size)
    }
}

/// Three dots in a travelling wave inside a soft bubble, like a typing indicator.
struct OpenChamberThinkingDots: View {
    let color: Color

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            GeometryReader { geo in
                let width = geo.size.width
                let bubbleHeight = min(geo.size.height, width * 0.78)
                let dot = width * 0.19
                ZStack {
                    Capsule()
                        .fill(color.opacity(0.22))
                        .frame(width: width, height: bubbleHeight)
                    HStack(spacing: dot * 0.55) {
                        ForEach(0..<3, id: \.self) { index in
                            let wave = max(0, sin(t * 2 * .pi * 1.2 - Double(index) * 0.95))
                            Circle()
                                .fill(color)
                                .frame(width: dot, height: dot)
                                .offset(y: -CGFloat(wave) * dot * 0.45)
                                .opacity(0.45 + 0.55 * wave)
                        }
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
    }
}

/// A rotating arc around a symbol for the running tool.
struct OpenChamberToolSpinner: View {
    let symbol: String
    let color: Color

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            GeometryReader { geo in
                let side = min(geo.size.width, geo.size.height)
                let line = max(1.5, side * 0.09)
                ZStack {
                    Circle().stroke(color.opacity(0.18), lineWidth: line)
                    Circle()
                        .trim(from: 0, to: 0.3)
                        .stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round))
                        .rotationEffect(.degrees(t.truncatingRemainder(dividingBy: 1.1) / 1.1 * 360))
                    Image(systemName: symbol)
                        .font(.system(size: side * 0.42, weight: .semibold))
                        .foregroundStyle(color)
                }
                .frame(width: side, height: side)
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
    }
}

/// A symbol that slowly breathes, for states waiting on the user.
struct OpenChamberBreathingSymbol: View {
    let symbol: String
    let color: Color

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let breath = (sin(t * 2 * .pi / 1.6) + 1) / 2
            Image(systemName: symbol)
                .resizable()
                .scaledToFit()
                .foregroundStyle(color)
                .scaleEffect(0.86 + 0.14 * breath)
                .opacity(0.6 + 0.4 * breath)
        }
    }
}

/// A checkmark that bounces once when it appears.
struct OpenChamberDoneCheck: View {
    let color: Color
    @State private var bounce = false

    var body: some View {
        GeometryReader { geo in
            // Drawn at 80% of the box so the bounce overshoot stays inside it.
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: min(geo.size.width, geo.size.height) * 0.8, weight: .semibold))
                .foregroundStyle(color)
                .symbolEffect(.bounce, value: bounce)
                .frame(width: geo.size.width, height: geo.size.height)
        }
        .onAppear { bounce.toggle() }
    }
}

/// Short trailing readout for the closed notch: animation plus elapsed time.
struct OpenChamberCompactReadout: View {
    let snapshot: OpenChamberStatusSnapshot
    var glyphSize: CGFloat = 14

    var body: some View {
        let headline = snapshot.headline
        // The activity itself lives in the logo badge; this side is time, then the outcome.
        HStack(spacing: 6) {
            switch headline {
            case .thinking, .tool, .waiting:
                if let since = snapshot.runningSince {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        readoutText(
                            OpenChamberFormatting.elapsed(since: since, now: context.date),
                            color: headline == .waiting ? headline.color : .white
                        )
                    }
                }
            case .finished, .error:
                // Pictogram only; inset so effects like the done bounce have room.
                OpenChamberStateGlyph(headline: headline, size: glyphSize + 2)
                    .padding(3)
            case .idle, .offline:
                EmptyView()
            }
        }
    }

    private func readoutText(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .contentTransition(.numericText())
    }
}

// MARK: - Page

struct OpenChamberStatusWidgetPageView: View {
    @ObservedObject var widget: Widget

    private var model: OpenChamberStatusWidgetModel? {
        widget.interactiveRuntime as? OpenChamberStatusWidgetModel
    }

    private var snapshot: OpenChamberStatusSnapshot {
        model?.snapshot ?? .offline
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if snapshot.activeSessions.isEmpty {
                emptyState
            } else {
                sessionList
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: snapshot)
    }

    // MARK: Header

    private var header: some View {
        let headline = snapshot.headline
        return HStack(spacing: 12) {
            OpenChamberProviderMark(assetName: snapshot.leadLogoAssetName, headline: headline, size: 26)
                .frame(width: 44, height: 44)
                .background(Color.white.opacity(0.07), in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(headline.label)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .contentTransition(.opacity)
                subtitle
            }

            Spacer(minLength: 8)

            OpenChamberStateGlyph(headline: headline, size: 22)
                .opacity(headline.isAttentionWorthy ? 1 : 0)
        }
    }

    @ViewBuilder
    private var subtitle: some View {
        if let since = snapshot.runningSince {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                subtitleText("\(agentText) · \(OpenChamberFormatting.elapsed(since: since, now: context.date))")
            }
        } else {
            subtitleText(snapshot.isOnline ? agentText : "Start OpenCode to see agent status")
        }
    }

    private func subtitleText(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(.white.opacity(0.45))
            .lineLimit(1)
    }

    private var agentText: String {
        switch snapshot.activeCount {
        case 0: "No agents running"
        case 1: "1 agent"
        default: "\(snapshot.activeCount) agents"
        }
    }

    // MARK: Sessions

    private var sessionList: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(snapshot.activeSessions.prefix(3)) { session in
                sessionRow(session)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private func sessionRow(_ session: OpenChamberSessionStatus) -> some View {
        let headline = session.headline
        return HStack(spacing: 10) {
            OpenChamberProviderMark(assetName: session.logoAssetName, headline: headline, size: 14)

            Text(session.title ?? "Untitled session")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.88))
                .lineLimit(1)

            Spacer(minLength: 8)

            OpenChamberStateGlyph(headline: headline, size: 13)

            if let since = session.runningSince {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(OpenChamberFormatting.elapsed(since: since, now: context.date))
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            OpenChamberStateGlyph(headline: snapshot.headline, size: 18)
            Text(snapshot.isOnline ? "All quiet" : "No OpenCode session has reported yet")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.5))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
