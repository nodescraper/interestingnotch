//
//  GitHubWidgetPageView.swift
//  InterestingNotch
//
//  Four frosted cards: your PRs, review requests, CI runs and an inbox
//  (assigned issues, Dependabot PRs, releases, notifications). Rows open
//  on GitHub; merge and re-run work right from the notch.
//

import SwiftUI

struct GitHubWidgetPageView: View {
    @ObservedObject var widget: Widget

    var body: some View {
        if let model = widget.interactiveRuntime as? GitHubWidgetModel {
            GitHubCardsView(model: model)
        } else {
            GHMessage(title: "GitHub unavailable", detail: nil)
        }
    }
}

private enum GHSection: String, CaseIterable, Identifiable {
    case prs, review, ci, inbox
    var id: String { rawValue }

    var title: String {
        switch self {
        case .prs: "Your PRs"
        case .review: "Review"
        case .ci: "CI"
        case .inbox: "Inbox"
        }
    }

    var symbol: String {
        switch self {
        case .prs: "arrow.triangle.pull"
        case .review: "eye"
        case .ci: "gearshape.2"
        case .inbox: "tray"
        }
    }
}

/// A sidebar of sections on the left, the chosen one full width on the right.
private struct GitHubCardsView: View {
    @ObservedObject var model: GitHubWidgetModel
    @State private var selection: GHSection?

    private var current: GHSection {
        if let selection { return selection }
        if model.runs.prefix(5).contains(where: \.failed) { return .ci }
        if !model.reviewRequests.isEmpty { return .review }
        if !model.myPRs.isEmpty { return .prs }
        return .inbox
    }

    var body: some View {
        if !model.isSignedIn {
            GHMessage(title: "GitHub", detail: model.errorMessage ?? "Add a GitHub token in Settings → GitHub.")
        } else if !model.hasLoaded {
            GHMessage(title: "Loading GitHub…", detail: model.errorMessage)
        } else {
            HStack(alignment: .top, spacing: NotchMetrics.gap) {
                VStack(spacing: NotchMetrics.gap / 2) {
                    ForEach(GHSection.allCases) { section in
                        sidebarButton(section)
                    }
                }
                .frame(width: 150)

                detail
                    .padding(NotchMetrics.cardPadding)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .widgetCardBackground(radius: 14)
                    .id(current)
                    .transition(.opacity)
            }
            .animation(.smooth(duration: 0.2), value: current)
        }
    }

    // MARK: Sidebar

    private func count(_ section: GHSection) -> Int {
        switch section {
        case .prs: model.myPRs.count
        case .review: model.reviewRequests.count
        case .ci: model.runs.filter(\.isRunning).count
        case .inbox: model.inbox.count
        }
    }

    /// One-line status under the section name.
    private func summary(_ section: GHSection) -> (String, Color) {
        switch section {
        case .prs:
            let failing = model.myPRs.filter { $0.checks == .failure }.count
            if failing > 0 { return ("\(failing) failing", .red) }
            let approved = model.myPRs.filter { $0.reviewDecision == "APPROVED" }.count
            if approved > 0 { return ("\(approved) approved", .green) }
            return (model.myPRs.isEmpty ? "None open" : "\(model.myPRs.count) open", .white.opacity(0.45))
        case .review:
            return (model.reviewRequests.isEmpty ? "All clear" : "\(model.reviewRequests.count) waiting",
                    model.reviewRequests.isEmpty ? .white.opacity(0.45) : .blue)
        case .ci:
            let running = model.runs.filter(\.isRunning).count
            if running > 0 { return ("\(running) running", .orange) }
            if model.runs.prefix(5).contains(where: \.failed) { return ("Failed run", .red) }
            return (model.runs.isEmpty ? "No runs" : "All passing", model.runs.isEmpty ? .white.opacity(0.45) : .green)
        case .inbox:
            return (model.unreadCount > 0 ? "\(model.unreadCount) unread" : "Caught up", .white.opacity(0.45))
        }
    }

    private func sidebarButton(_ section: GHSection) -> some View {
        let selected = section == current
        let (text, color) = summary(section)
        return Button { selection = section } label: {
            HStack(spacing: 8) {
                Image(systemName: section.symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(selected ? 0.95 : 0.6))
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 0) {
                    Text(section.title)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(selected ? 0.95 : 0.75))
                    Text(text)
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(color)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(selected ? 0.14 : 0.05))
            }
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: Detail

    @ViewBuilder
    private var detail: some View {
        VStack(alignment: .leading, spacing: 8) {
            // The sidebar names the section; this line only holds actions/warnings.
            if (current == .inbox && model.unreadCount > 0) || model.errorMessage != nil {
            HStack(spacing: 6) {
                Spacer()
                if current == .inbox && model.unreadCount > 0 {
                    GHPill("Mark all read", color: .white.opacity(0.25), busy: model.busy.contains("notifications")) {
                        model.markAllRead()
                    }
                }
                if let error = model.errorMessage {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.orange)
                        .help(error)
                }
            }
            }
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 9) {
                    switch current {
                    case .prs:
                        if model.myPRs.isEmpty { empty("No open pull requests") }
                        ForEach(model.myPRs) { pr in PRRow(pr: pr, model: model, showMerge: true) }
                    case .review:
                        if model.reviewRequests.isEmpty { empty("Nothing waiting for your review") }
                        ForEach(model.reviewRequests) { pr in PRRow(pr: pr, model: model, showMerge: false) }
                    case .ci:
                        if model.runs.isEmpty { empty("No recent runs") }
                        ForEach(model.runs) { run in RunRow(run: run, model: model) }
                    case .inbox:
                        if model.inbox.isEmpty { empty("All caught up") }
                        ForEach(model.inbox) { item in InboxRow(item: item, model: model) }
                    }
                }
            }
        }
    }

    private func empty(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11.5, weight: .medium, design: .rounded))
            .foregroundStyle(.white.opacity(0.35))
            .frame(maxWidth: .infinity)
            .padding(.top, 30)
    }
}

// MARK: - Rows

private func relative(_ date: Date) -> String {
    let seconds = max(0, -date.timeIntervalSinceNow)
    switch seconds {
    case ..<60: return "now"
    case ..<3600: return "\(Int(seconds / 60))m ago"
    case ..<86_400: return "\(Int(seconds / 3600))h ago"
    default: return "\(Int(seconds / 86_400))d ago"
    }
}

private struct PRRow: View {
    let pr: GHPullRequest
    @ObservedObject var model: GitHubWidgetModel
    let showMerge: Bool
    @State private var confirming = false

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Circle().fill(pr.checks.color).frame(width: 7, height: 7).padding(.top, 4)
            VStack(alignment: .leading, spacing: 1) {
                Text(pr.title)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(pr.isDraft ? 0.5 : 0.9))
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Text("\(pr.repo)#\(pr.number) · \(relative(pr.updatedAt))")
                        .foregroundStyle(.white.opacity(0.4))
                    Text(showMerge ? pr.reviewText : pr.author)
                        .foregroundStyle(showMerge ? pr.reviewColor : .white.opacity(0.4))
                }
                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                .lineLimit(1)
            }
            Spacer(minLength: 0)
            if showMerge && pr.canMerge && pr.reviewDecision == "APPROVED" {
                GHPill(confirming ? "Sure?" : "Merge", color: .purple, busy: model.busy.contains(pr.id)) {
                    if confirming { model.merge(pr); confirming = false } else { confirming = true }
                }
                .onHover { if !$0 { confirming = false } }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { model.open(pr.url) }
        .help(pr.title)
    }
}

private struct RunRow: View {
    let run: GHRun
    @ObservedObject var model: GitHubWidgetModel

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Group {
                if run.isRunning {
                    SpinningArc(color: .orange, lineWidth: 1.6)
                        .frame(width: 9, height: 9)
                } else {
                    Image(systemName: run.symbol)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(run.color)
                }
            }
            .frame(width: 10, height: 10)
            .padding(.top, 2)
            VStack(alignment: .leading, spacing: 1) {
                Text(run.name)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                Text("\(run.repo) · \(run.branch) · \(run.actor)")
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.4))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if run.failed {
                GHPill("Re-run", color: .red, busy: model.busy.contains("run-\(run.id)")) {
                    model.rerunFailed(run)
                }
            } else {
                Text(duration)
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.35))
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { model.open(run.url) }
    }

    private var duration: String {
        let end = run.isRunning ? Date() : run.updatedAt
        let seconds = max(0, Int(end.timeIntervalSince(run.startedAt)))
        return seconds >= 3600 ? "\(seconds / 3600)h \(seconds % 3600 / 60)m" : "\(seconds / 60)m \(seconds % 60)s"
    }
}

private struct InboxRow: View {
    let item: GHInboxItem
    @ObservedObject var model: GitHubWidgetModel

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: item.symbol)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(item.color)
                .frame(width: 10)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                Text([item.repo, item.detail, relative(item.updatedAt)].compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.4))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .onTapGesture { model.open(item.url) }
        .help(item.title)
    }
}

private struct GHPill: View {
    let title: String
    let color: Color
    let busy: Bool
    let action: () -> Void

    init(_ title: String, color: Color, busy: Bool, action: @escaping () -> Void) {
        self.title = title
        self.color = color
        self.busy = busy
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Group {
                if busy {
                    ProgressView().controlSize(.mini)
                } else {
                    Text(title)
                }
            }
            .font(.system(size: 9.5, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .frame(height: 18)
            .background(color.opacity(0.55), in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(busy)
    }
}

private struct GHMessage: View {
    let title: String
    let detail: String?

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "chevron.left.forwardslash.chevron.right")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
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
