//
//  OpenChamberStatusWidgetPageView.swift
//  InterestingNotch
//
//  OpenChamber status page. Same padding, track color, and centered footer as
//  the OpenCode Go and System Monitor pages so it reads as one widget family.
//

import SwiftUI

struct OpenChamberStatusWidgetPageView: View {
    @ObservedObject var widget: Widget

    private var model: OpenChamberStatusWidgetModel? {
        widget.interactiveRuntime as? OpenChamberStatusWidgetModel
    }

    private var snapshot: OpenChamberStatusSnapshot {
        model?.snapshot ?? .offline
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .frame(maxWidth: .infinity, alignment: .leading)

            sessionList
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            footer
                .padding(.top, 8)
        }
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - Header

    private var header: some View {
        let headline = snapshot.headline
        return HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(headline.color.opacity(0.18))
                Image(systemName: headline.symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(headline.color)
                    .symbolEffect(.pulse, isActive: headline == .waiting || headline == .thinking)
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 2) {
                Text(headline.label)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .contentTransition(.opacity)

                Text(activeText)
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1)
            }
        }
    }

    private var activeText: String {
        guard snapshot.isOnline else { return "Start OpenCode to see agent status" }
        switch snapshot.activeCount {
        case 0: return "No agents running"
        case 1: return "1 agent active"
        default: return "\(snapshot.activeCount) agents active"
        }
    }

    // MARK: - Session list

    @ViewBuilder
    private var sessionList: some View {
        if snapshot.activeSessions.isEmpty {
            emptyState
        } else {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(snapshot.activeSessions.prefix(4)) { session in
                    sessionRow(session)
                }
            }
            .padding(.top, 12)
        }
    }

    private func sessionRow(_ session: OpenChamberSessionStatus) -> some View {
        let headline = headline(for: session)
        return HStack(spacing: 8) {
            Image(systemName: headline.symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(headline.color)
                .frame(width: 14)

            Text(session.title ?? session.id)
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)

            Spacer(minLength: 8)

            Text(headline.label)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(headline.color)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func headline(for session: OpenChamberSessionStatus) -> OpenChamberStatusSnapshot.Headline {
        switch session.state {
        case .waiting: .waiting
        case .error: .error
        case .tool: .tool(session.tool)
        case .thinking: .thinking
        case .idle: .idle
        }
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Image(systemName: snapshot.isOnline ? "moon.zzz.fill" : "wifi.slash")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white.opacity(0.35))
            Text(snapshot.isOnline ? "All quiet" : "No OpenCode session has reported yet")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.5))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 5) {
            Image(systemName: "bubble.left.and.text.bubble.right.fill")
                .font(.system(size: 10, weight: .medium))
            Text(footerText)
                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                .lineLimit(1)
        }
        .foregroundStyle(.white.opacity(0.38))
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private var footerText: String {
        let count = snapshot.connectedProcesses
        guard count > 0 else { return "OpenChamber" }
        return count == 1 ? "1 OpenCode process connected" : "\(count) OpenCode processes connected"
    }
}
