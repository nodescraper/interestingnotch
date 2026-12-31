//
//  OpenChamberStatusWidgetPageView.swift
//  InterestingNotch
//
//  OpenChamber status page, plus the small animated pieces shared with the
//  closed-notch activity: provider logo, thinking dots, tool spinner,
//  breathing "needs you" glyph and a one-shot "done" check.
//

import AppKit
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

/// The live activity while an agent works; the provider logo once it's done.
struct OpenChamberBadgedProviderMark: View {
    let assetName: String?
    let headline: OpenChamberStatusSnapshot.Headline
    var size: CGFloat

    var body: some View {
        Group {
            if showsActivity {
                // Only the status while the agent works; the provider shows once it's done.
                OpenChamberStateGlyph(headline: headline, size: size)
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

/// Three dots in a travelling wave, like a typing indicator. Uses looping
/// animations (render-only) instead of a per-frame timeline, so the notch
/// isn't re-laid out every frame.
struct OpenChamberThinkingDots: View {
    let color: Color
    @State private var up = false

    var body: some View {
        GeometryReader { geo in
            let dot = geo.size.width * 0.22
            HStack(spacing: dot * 0.55) {
                ForEach(0..<3, id: \.self) { index in
                    Circle()
                        .fill(color)
                        .frame(width: dot, height: dot)
                        .offset(y: up ? -dot * 0.45 : 0)
                        .opacity(up ? 1 : 0.45)
                        .animation(
                            .easeInOut(duration: 0.42).repeatForever(autoreverses: true).delay(Double(index) * 0.14),
                            value: up
                        )
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .onAppear { up = true }
    }
}

/// A rotating arc around a symbol for the running tool.
struct OpenChamberToolSpinner: View {
    let symbol: String
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let line = max(1.5, side * 0.09)
            ZStack {
                Circle().stroke(color.opacity(0.18), lineWidth: line)
                SpinningArc(color: color, lineWidth: line, length: 0.3, period: 1.1)
                Image(systemName: symbol)
                    .font(.system(size: side * 0.42, weight: .semibold))
                    .foregroundStyle(color)
            }
            .frame(width: side, height: side)
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

/// An arc spinning forever. The rotation is a looping animation, which
/// SwiftUI renders without rebuilding or re-laying out any views.
struct SpinningArc: View {
    let color: Color
    let lineWidth: CGFloat
    var length: CGFloat = 0.3
    var period: Double = 1.1
    @State private var spinning = false

    var body: some View {
        Circle()
            .trim(from: 0, to: length)
            .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            .rotationEffect(.degrees(spinning ? 360 : 0))
            .animation(.linear(duration: period).repeatForever(autoreverses: false), value: spinning)
            .onAppear { spinning = true }
    }
}

/// A symbol that slowly breathes, for states waiting on the user.
struct OpenChamberBreathingSymbol: View {
    let symbol: String
    let color: Color
    @State private var breathing = false

    var body: some View {
        Image(systemName: symbol)
            .resizable()
            .scaledToFit()
            .foregroundStyle(color)
            .scaleEffect(breathing ? 1 : 0.86)
            .opacity(breathing ? 1 : 0.6)
            .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: breathing)
            .onAppear { breathing = true }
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

/// Agent cards: one session in detail, or a list to pick from when several
/// sessions reported in the last half hour.
struct OpenChamberStatusWidgetPageView: View {
    @ObservedObject var widget: Widget

    @State private var selectedID: String?
    @State private var isReplying = false
    @State private var replyText = ""
    @State private var sentSessionID: String?
    @State private var showUsage = false
    @FocusState private var replyFocused: Bool

    private static let zoom: AnyTransition = .scale(scale: 0.94, anchor: .center).combined(with: .opacity)

    private var model: OpenChamberStatusWidgetModel? {
        widget.interactiveRuntime as? OpenChamberStatusWidgetModel
    }

    private var snapshot: OpenChamberStatusSnapshot {
        model?.snapshot ?? .offline
    }

    /// The session shown in detail: the picked one, or the only one.
    private var detailSession: OpenChamberSessionStatus? {
        if let selectedID, let match = snapshot.sessions.first(where: { $0.id == selectedID }) { return match }
        return snapshot.sessions.count == 1 ? snapshot.sessions.first : nil
    }

    var body: some View {
        Group {
            // Same zoom as switching tabs, so the tab appears like every other.
            if showUsage {
                OpenChamberUsageView { showUsage = false }
                    .transition(Self.zoom)
            } else if snapshot.sessions.isEmpty {
                emptyState
                    .transition(Self.zoom)
            } else if let session = detailSession {
                detail(session)
                    .transition(Self.zoom)
            } else {
                list
                    .transition(Self.zoom)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .animation(.spring(response: 0.4, dampingFraction: 0.86), value: snapshot)
        .animation(.spring(response: 0.35, dampingFraction: 0.86), value: selectedID)
        .animation(.spring(response: 0.3, dampingFraction: 0.86), value: isReplying)
        .animation(.spring(response: 0.35, dampingFraction: 0.86), value: showUsage)
        .onDisappear { endReply() }
    }

    // MARK: List

    private var list: some View {
        VStack(alignment: .leading, spacing: NotchMetrics.gap) {
            HStack(spacing: 6) {
                Text("Agents")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text("\(snapshot.activeCount) working · \(snapshot.sessions.count) total")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
                Spacer()
                usageButton
                openButton
            }
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: NotchMetrics.gap / 2) {
                    ForEach(snapshot.sessions) { session in
                        Button { selectedID = session.id } label: { row(session) }
                            .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func row(_ session: OpenChamberSessionStatus) -> some View {
        HStack(spacing: 10) {
            OpenChamberAgentAvatar(session: session, size: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(session.title ?? "Untitled session")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                Text(session.project ?? session.model ?? "OpenCode")
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            OpenChamberStatusLine(session: session, compact: true)
            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white.opacity(0.3))
        }
        .padding(.horizontal, NotchMetrics.cardPadding)
        .padding(.vertical, 6)
        .widgetCardBackground(radius: 12)
        .contentShape(Rectangle())
    }

    // MARK: Detail

    private func detail(_ session: OpenChamberSessionStatus) -> some View {
        VStack(alignment: .leading, spacing: NotchMetrics.gap) {
            detailHeader(session)
            card(session)
        }
    }

    private func detailHeader(_ session: OpenChamberSessionStatus) -> some View {
        HStack(spacing: 6) {
            if snapshot.sessions.count > 1 {
                Button {
                    endReply()
                    selectedID = nil
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.7))
                        .frame(width: 22, height: 22)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .help("All agents")
            }
            Text(session.project ?? "OpenCode")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
            if let title = session.title {
                Text(title)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if let fraction = session.contextFraction {
                OpenChamberContextPill(fraction: fraction)
            }
            usageButton
        }
    }

    private func card(_ session: OpenChamberSessionStatus) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                OpenChamberAgentAvatar(session: session, size: 40)
                VStack(alignment: .leading, spacing: 3) {
                    OpenChamberStatusLine(session: session, compact: false)
                    if let tool = session.tool {
                        Label {
                            Text([tool, session.toolDetail].compactMap { $0 }.joined(separator: " · "))
                                .lineLimit(1)
                                .truncationMode(.middle)
                        } icon: {
                            Image(systemName: OpenChamberToolSymbol.symbol(for: tool))
                        }
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.6))
                    }
                    if let message = session.message {
                        Text(message)
                            .font(.system(size: 11.5, weight: .regular, design: .rounded))
                            .foregroundStyle(.white.opacity(0.78))
                            .lineLimit(3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            // Long messages fade out instead of ending on "…".
                            .mask(LinearGradient(stops: [.init(color: .black, location: 0.6), .init(color: .black.opacity(0.25), location: 1)], startPoint: .top, endPoint: .bottom))
                    }
                }
                Spacer(minLength: 0)
            }
            Spacer(minLength: 0)
            actions(session)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetCard()
    }

    @ViewBuilder
    private func actions(_ session: OpenChamberSessionStatus) -> some View {
        let canReply = snapshot.replyableSessionIDs.contains(session.id)
        if isReplying && canReply {
            HStack(spacing: 8) {
                TextField("Reply to \(session.project ?? "the agent")…", text: $replyText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white)
                    .focused($replyFocused)
                    .onSubmit { send(to: session) }
                    .onExitCommand { endReply() }
                    .padding(.horizontal, 12)
                    .frame(height: 28)
                    .background(Color.white.opacity(0.1), in: Capsule())
                Button { send(to: session) } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: 28, height: 28)
                        .background(Color.white.opacity(replyText.isEmpty ? 0.35 : 1), in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(replyText.trimmingCharacters(in: .whitespaces).isEmpty)
                Button { endReply() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.6))
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .help("Cancel (Esc)")
            }
            .transition(.opacity.combined(with: .move(edge: .bottom)))
        } else {
            HStack(spacing: 8) {
                if canReply {
                    pillButton(sentSessionID == session.id ? "Sent" : "Reply",
                               symbol: sentSessionID == session.id ? "checkmark" : "arrowshape.turn.up.left.fill") {
                        beginReply()
                    }
                }
                Spacer()
                openButton
            }
        }
    }

    /// Opens the Usage subpage (subscription left per provider).
    private var usageButton: some View {
        pillButton("Usage", symbol: "gauge.with.dots.needle.50percent") {
            endReply()
            showUsage = true
        }
        .help("Subscription usage")
    }

    private var openButton: some View {
        pillButton("Open", symbol: "arrow.up.right") { model?.openOpenChamber() }
            .help("Open OpenChamber")
    }

    private func pillButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(title)
                Image(systemName: symbol).font(.system(size: 9.5, weight: .bold))
            }
            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
            .foregroundStyle(.white.opacity(0.9))
            .padding(.horizontal, 11)
            .frame(height: 26)
            .background(Color.white.opacity(0.1), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: Reply

    private func beginReply() {
        sentSessionID = nil
        isReplying = true
        NotchKeyboard.begin()
        DispatchQueue.main.async { replyFocused = true }
    }

    private func endReply() {
        guard isReplying else { return }
        isReplying = false
        replyFocused = false
        replyText = ""
        NotchKeyboard.end()
    }

    private func send(to session: OpenChamberSessionStatus) {
        guard model?.sendReply(replyText, to: session.id) == true else { return }
        endReply()
        sentSessionID = session.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            if sentSessionID == session.id { sentSessionID = nil }
        }
    }

    // MARK: Empty

    private var emptyState: some View {
        VStack(spacing: 8) {
            OpenChamberStateGlyph(headline: snapshot.headline, size: 20)
            Text(snapshot.isOnline ? "No agent activity in the last 30 minutes" : "Start OpenChamber to see your agents")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.5))
            if snapshot.isOnline {
                HStack(spacing: 6) {
                    usageButton
                    openButton
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Card pieces

/// "Working · Step 3 · 1:24" in the state color, or "Done 4 min ago".
struct OpenChamberStatusLine: View {
    let session: OpenChamberSessionStatus
    let compact: Bool

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(text(now: context.date))
                .font(.system(size: compact ? 11 : 12.5, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .contentTransition(.numericText())
        }
    }

    private var color: Color {
        switch session.state {
        case .idle: session.finishedAt == nil ? .white.opacity(0.45) : .green
        case .thinking, .tool: Color(red: 1.0, green: 0.62, blue: 0.26)
        default: session.headline.color
        }
    }

    private func text(now: Date) -> String {
        switch session.state {
        case .idle:
            guard let finished = session.finishedAt else { return "Idle" }
            let minutes = Int(now.timeIntervalSince1970 - finished / 1000) / 60
            return minutes < 1 ? "Done just now" : "Done \(minutes) min ago"
        case .waiting: return "Needs you"
        case .error: return "Error"
        case .thinking, .tool:
            var parts = ["Working"]
            if !compact, let steps = session.steps, steps > 0 { parts.append("Step \(steps)") }
            if let since = session.runningSince { parts.append(OpenChamberFormatting.elapsed(since: since, now: now)) }
            return parts.joined(separator: " · ")
        }
    }
}

/// Provider logo inside a ring: spinning while working, full when done.
struct OpenChamberAgentAvatar: View {
    let session: OpenChamberSessionStatus
    var size: CGFloat

    var body: some View {
        let line = max(2, size * 0.07)
        ZStack {
            Circle().fill(Color.white.opacity(0.07))
            Circle().stroke(Color.white.opacity(0.1), lineWidth: line)
            ring(line: line)
            OpenChamberProviderMark(assetName: session.logoAssetName, headline: session.headline, size: size * 0.48)
        }
        .frame(width: size, height: size)
    }

    @ViewBuilder
    private func ring(line: CGFloat) -> some View {
        switch session.state {
        case .thinking, .tool:
            SpinningArc(color: Color(red: 1.0, green: 0.62, blue: 0.26), lineWidth: line, length: 0.28, period: 1.2)
        case .waiting, .error:
            Circle().stroke(session.headline.color, lineWidth: line)
        case .idle:
            if session.finishedAt != nil {
                Circle().stroke(Color.green.opacity(0.8), lineWidth: line)
            }
        }
    }
}

/// "29% context" with a small gauge.
struct OpenChamberContextPill: View {
    let fraction: Double

    var body: some View {
        HStack(spacing: 5) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.15), lineWidth: 2)
                Circle()
                    .trim(from: 0, to: fraction)
                    .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 11, height: 11)
            Text("\(Int((fraction * 100).rounded()))% context")
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.7))
        }
        .padding(.horizontal, 9)
        .frame(height: 22)
        .background(Color.white.opacity(0.08), in: Capsule())
        .help("Context window used by the latest step")
    }

    private var tint: Color {
        fraction > 0.8 ? .red : fraction > 0.6 ? Color(red: 1.0, green: 0.62, blue: 0.26) : .white
    }
}
