//
//  GitHubWidgetModel.swift
//  InterestingNotch
//
//  Pull requests, review requests, CI runs and an inbox (assigned issues,
//  Dependabot PRs, releases, unread notifications) for the signed-in user.
//  Signs in with a classic personal access token (fine-grained tokens can't
//  read notifications).
//  Polls every 60 s; REST calls send ETags so unchanged data costs nothing.
//

import AppKit
import Defaults
import Foundation
import SwiftUI

// MARK: - Models

enum GHChecks: String, Equatable {
    case success, failure, pending, none

    init(rollup: String?) {
        switch rollup {
        case "SUCCESS": self = .success
        case "FAILURE", "ERROR": self = .failure
        case "PENDING", "EXPECTED": self = .pending
        default: self = .none
        }
    }

    var color: Color {
        switch self {
        case .success: .green
        case .failure: .red
        case .pending: .orange
        case .none: .white.opacity(0.3)
        }
    }
}

struct GHPullRequest: Identifiable, Equatable {
    let id: String
    let number: Int
    let title: String
    let url: URL
    let repo: String
    let author: String
    let branch: String
    let isDraft: Bool
    let checks: GHChecks
    /// APPROVED, CHANGES_REQUESTED, REVIEW_REQUIRED or nil.
    let reviewDecision: String?
    let hasConflicts: Bool
    let mergeMethod: String
    let updatedAt: Date

    var canMerge: Bool {
        !isDraft && !hasConflicts && checks != .failure && checks != .pending
            && reviewDecision != "CHANGES_REQUESTED" && reviewDecision != "REVIEW_REQUIRED"
    }

    var reviewText: String {
        if isDraft { return "Draft" }
        if hasConflicts { return "Conflicts" }
        switch reviewDecision {
        case "APPROVED": return "Approved"
        case "CHANGES_REQUESTED": return "Changes requested"
        case "REVIEW_REQUIRED": return "Review required"
        default: return "Open"
        }
    }

    var reviewColor: Color {
        if hasConflicts { return .orange }
        switch reviewDecision {
        case "APPROVED": return .green
        case "CHANGES_REQUESTED": return .red
        default: return .white.opacity(0.45)
        }
    }
}

struct GHRun: Identifiable, Equatable {
    let id: Int
    let repo: String
    let name: String
    let branch: String
    /// queued, in_progress, completed…
    let status: String
    /// success, failure, cancelled… when completed.
    let conclusion: String?
    let url: URL
    let actor: String
    let startedAt: Date
    let updatedAt: Date

    var isRunning: Bool { status != "completed" }
    var failed: Bool { conclusion == "failure" || conclusion == "timed_out" }

    var color: Color {
        if isRunning { return .orange }
        switch conclusion {
        case "success": return .green
        case "failure", "timed_out": return .red
        default: return .white.opacity(0.4)
        }
    }

    var symbol: String {
        if isRunning { return "circle.dashed" }
        switch conclusion {
        case "success": return "checkmark.circle.fill"
        case "failure", "timed_out": return "xmark.circle.fill"
        case "cancelled": return "stop.circle.fill"
        default: return "minus.circle.fill"
        }
    }
}

struct GHInboxItem: Identifiable, Equatable {
    enum Kind: Equatable { case issue, dependabot, release, notification }
    let id: String
    let kind: Kind
    let title: String
    let repo: String
    let url: URL
    let updatedAt: Date
    var detail: String?

    var symbol: String {
        switch kind {
        case .issue: "smallcircle.filled.circle"
        case .dependabot: "shippingbox.fill"
        case .release: "tag.fill"
        case .notification: "bell.fill"
        }
    }

    var color: Color {
        switch kind {
        case .issue: .green
        case .dependabot: .blue
        case .release: .purple
        case .notification: .white.opacity(0.7)
        }
    }
}

struct GHAlert: Equatable {
    let id = UUID()
    let title: String
    let message: String
    let symbol: String
    let color: Color
}

// MARK: - Token storage

/// The access token, in a file only this user can read inside the sandbox container.
enum GitHubToken {
    private static var fileURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("GitHub", isDirectory: true)
            .appendingPathComponent("token")
    }

    static func read() -> String? {
        guard let url = fileURL, let token = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    @discardableResult
    static func save(_ token: String?) -> Bool {
        guard let url = fileURL else { return false }
        let fm = FileManager.default
        guard let token, !token.isEmpty else { try? fm.removeItem(at: url); return true }
        do {
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                                   attributes: [.posixPermissions: 0o700])
            try Data(token.utf8).write(to: url, options: .atomic)
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            return true
        } catch {
            return false
        }
    }
}

enum GitHubError: LocalizedError {
    case notSignedIn, http(Int, String?)

    var errorDescription: String? {
        switch self {
        case .notSignedIn: "Add a GitHub token in Settings."
        case .http(401, _): "GitHub didn't accept the token. Add a new one in Settings."
        case .http(let code, let message): message ?? "GitHub returned \(code)."
        }
    }
}

// MARK: - Runtime model

@MainActor
final class GitHubWidgetModel: ObservableObject, InteractiveWidgetRuntime {
    let interactiveKind: WidgetManifest.Interactive.Kind = .github
    let widgetID: String

    @Published private(set) var login: String?
    @Published private(set) var myPRs: [GHPullRequest] = []
    @Published private(set) var reviewRequests: [GHPullRequest] = []
    @Published private(set) var runs: [GHRun] = []
    @Published private(set) var inbox: [GHInboxItem] = []
    @Published private(set) var unreadCount = 0
    @Published private(set) var errorMessage: String?
    @Published private(set) var hasLoaded = false
    @Published private(set) var alert: GHAlert?
    /// Actions in flight (re-run / merge), by item id.
    @Published private(set) var busy: Set<String> = []

    private var token: String?
    private var pollTask: Task<Void, Never>?
    private var alertTask: Task<Void, Never>?
    private var etags: [String: (etag: String, body: Data)] = [:]
    private var notificationItems: [GHInboxItem] = []
    private let pollInterval: Duration = .seconds(60)

    init(widgetID: String) {
        self.widgetID = widgetID
        token = GitHubToken.read()
        login = Defaults[.githubLogin].isEmpty ? nil : Defaults[.githubLogin]
        startPolling()
    }

    deinit {
        pollTask?.cancel()
    }

    var isSignedIn: Bool { token != nil }

    /// Runs on your branches that are still going, oldest first.
    var activeRuns: [GHRun] {
        let branches = Set(myPRs.map { "\($0.repo)#\($0.branch)" })
        return runs.filter { run in
            run.isRunning && (run.actor == login || branches.contains("\(run.repo)#\(run.branch)"))
        }
        .sorted { $0.startedAt < $1.startedAt }
    }

    var showsInClosedNotch: Bool {
        Defaults[.githubShowInClosedNotch] && !activeRuns.isEmpty
    }

    // MARK: Sign-in (personal access token)

    /// Saves a pasted token and checks it by loading everything once.
    func signIn(token newToken: String) async {
        let trimmed = newToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        token = trimmed
        etags = [:]
        hasLoaded = false
        await refresh()
        if hasLoaded {
            GitHubToken.save(trimmed)
        } else {
            token = GitHubToken.read()
        }
    }

    func signOut() {
        token = nil
        GitHubToken.save(nil)
        Defaults[.githubLogin] = ""
        login = nil
        myPRs = []; reviewRequests = []; runs = []; inbox = []; unreadCount = 0
        etags = [:]
        hasLoaded = false
    }

    // MARK: Actions

    func open(_ url: URL) { NSWorkspace.shared.open(url) }

    func rerunFailed(_ run: GHRun) {
        perform(id: "run-\(run.id)") { [self] in
            _ = try await rest("repos/\(run.repo)/actions/runs/\(run.id)/rerun-failed-jobs", method: "POST")
        }
    }

    func merge(_ pr: GHPullRequest) {
        perform(id: pr.id) { [self] in
            _ = try await graphQL("""
            mutation($id: ID!, $method: PullRequestMergeMethod!) {
              mergePullRequest(input: {pullRequestId: $id, mergeMethod: $method}) { clientMutationId }
            }
            """, variables: ["id": pr.id, "method": pr.mergeMethod])
            show(GHAlert(title: "Merged", message: "\(pr.repo.split(separator: "/").last ?? "")#\(pr.number)",
                         symbol: "arrow.triangle.merge", color: .purple))
        }
    }

    func markAllRead() {
        perform(id: "notifications") { [self] in
            _ = try await rest("notifications", method: "PUT", body: ["read": true])
            unreadCount = 0
            notificationItems = []
        }
    }

    private func perform(id: String, _ work: @escaping () async throws -> Void) {
        busy.insert(id)
        Task {
            do {
                try await work()
                try? await Task.sleep(for: .seconds(2))
                await refresh()
            } catch {
                errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
            busy.remove(id)
        }
    }

    private func show(_ next: GHAlert) {
        guard Defaults[.githubAlerts] else { return }
        alert = next
        alertTask?.cancel()
        alertTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            self?.alert = nil
        }
    }

    // MARK: Polling

    func startPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: self?.pollInterval ?? .seconds(60))
            }
        }
    }

    func refresh() async {
        guard token != nil else { return }
        do {
            try await loadGraph()
            try await loadRuns()
            try await loadNotifications()
            errorMessage = nil
            hasLoaded = true
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            if case GitHubError.http(401, _) = error { signOut() }
        }
    }

    private static let prFields = """
    id number title url isDraft updatedAt mergeable reviewDecision headRefName
    author { login }
    repository { nameWithOwner viewerDefaultMergeMethod }
    commits(last: 1) { nodes { commit { statusCheckRollup { state } } } }
    """

    private func loadGraph() async throws {
        let owner = login.map { " user:\($0)" } ?? ""
        let data = try await graphQL("""
        query {
          viewer {
            login
            pullRequests(first: 20, states: OPEN, orderBy: {field: UPDATED_AT, direction: DESC}) { nodes { \(Self.prFields) } }
          }
          reviews: search(query: "is:open is:pr review-requested:@me archived:false", type: ISSUE, first: 20) {
            nodes { ... on PullRequest { \(Self.prFields) } }
          }
          issues: search(query: "is:open is:issue assignee:@me archived:false", type: ISSUE, first: 20) {
            nodes { ... on Issue { id number title url updatedAt repository { nameWithOwner } } }
          }
          bots: search(query: "is:open is:pr author:app/dependabot archived:false\(owner)", type: ISSUE, first: 20) {
            nodes { ... on PullRequest { id number title url updatedAt repository { nameWithOwner } } }
          }
        }
        """)
        let viewer = data["viewer"] as? [String: Any]
        if let name = viewer?["login"] as? String, name != login {
            login = name
            Defaults[.githubLogin] = name
        }
        let mine = ((viewer?["pullRequests"] as? [String: Any])?["nodes"] as? [[String: Any]] ?? []).compactMap(Self.parsePR)
        let reviews = ((data["reviews"] as? [String: Any])?["nodes"] as? [[String: Any]] ?? []).compactMap(Self.parsePR)
            .sorted { $0.updatedAt < $1.updatedAt }
        let issues = ((data["issues"] as? [String: Any])?["nodes"] as? [[String: Any]] ?? []).compactMap {
            Self.parseInbox($0, kind: .issue)
        }
        let bots = ((data["bots"] as? [String: Any])?["nodes"] as? [[String: Any]] ?? []).compactMap {
            Self.parseInbox($0, kind: .dependabot)
        }

        if hasLoaded { diffPRs(old: myPRs, new: mine, oldReviews: reviewRequests, newReviews: reviews) }
        if mine != myPRs { myPRs = mine }
        if reviews != reviewRequests { reviewRequests = reviews }
        updateInbox(issues: issues, bots: bots)
    }

    private func diffPRs(old: [GHPullRequest], new: [GHPullRequest], oldReviews: [GHPullRequest], newReviews: [GHPullRequest]) {
        let before = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for pr in new {
            guard let previous = before[pr.id] else { continue }
            let label = "\(pr.repo.split(separator: "/").last ?? "")#\(pr.number)"
            if previous.checks == .pending, pr.checks == .success {
                show(GHAlert(title: "Checks passed", message: label, symbol: "checkmark.circle.fill", color: .green))
            } else if previous.checks != .failure, pr.checks == .failure {
                show(GHAlert(title: "Checks failed", message: label, symbol: "xmark.circle.fill", color: .red))
            }
            if previous.reviewDecision != pr.reviewDecision {
                if pr.reviewDecision == "APPROVED" {
                    show(GHAlert(title: "Approved", message: label, symbol: "hand.thumbsup.fill", color: .green))
                } else if pr.reviewDecision == "CHANGES_REQUESTED" {
                    show(GHAlert(title: "Changes requested", message: label, symbol: "exclamationmark.bubble.fill", color: .orange))
                }
            }
        }
        let known = Set(oldReviews.map(\.id))
        if let fresh = newReviews.first(where: { !known.contains($0.id) }) {
            show(GHAlert(title: "Review requested", message: "\(fresh.author): \(fresh.title)",
                         symbol: "eye.fill", color: .blue))
        }
    }

    private func loadRuns() async throws {
        let extra = Defaults[.githubExtraRepos].map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.contains("/") }
        var repos: [String] = []
        for repo in myPRs.map(\.repo) + extra where !repos.contains(repo) { repos.append(repo) }
        var all: [GHRun] = []
        for repo in repos.prefix(8) {
            guard let json = try? await rest("repos/\(repo)/actions/runs?per_page=6") as? [String: Any],
                  let items = json["workflow_runs"] as? [[String: Any]]
            else { continue }
            all += items.compactMap { Self.parseRun($0, repo: repo) }
        }
        let sorted = all.sorted { $0.updatedAt > $1.updatedAt }.prefix(15).map { $0 }

        if hasLoaded {
            let previous = Dictionary(runs.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            let branches = Set(myPRs.map { "\($0.repo)#\($0.branch)" })
            for run in sorted where !run.isRunning {
                guard previous[run.id]?.isRunning == true,
                      run.actor == login || branches.contains("\(run.repo)#\(run.branch)")
                else { continue }
                show(GHAlert(
                    title: run.failed ? "CI failed" : (run.conclusion == "success" ? "CI passed" : "CI finished"),
                    message: "\(run.name) · \(run.branch)",
                    symbol: run.symbol, color: run.color
                ))
            }
        }
        if sorted != runs { runs = sorted }
    }

    private func loadNotifications() async throws {
        guard let items = try await rest("notifications?per_page=30") as? [[String: Any]] else { return }
        unreadCount = items.count
        notificationItems = items.compactMap { item -> GHInboxItem? in
            guard let id = item["id"] as? String,
                  let subject = item["subject"] as? [String: Any],
                  let title = subject["title"] as? String,
                  let repo = (item["repository"] as? [String: Any])?["full_name"] as? String
            else { return nil }
            let type = subject["type"] as? String
            // API URLs → web URLs.
            let api = (subject["url"] as? String) ?? ""
            let web = api
                .replacingOccurrences(of: "https://api.github.com/repos/", with: "https://github.com/")
                .replacingOccurrences(of: "/pulls/", with: "/pull/")
            let url = URL(string: web.isEmpty ? "https://github.com/notifications" : web)
                ?? URL(string: "https://github.com/notifications")!
            return GHInboxItem(
                id: "n-\(id)", kind: type == "Release" ? .release : .notification,
                title: title, repo: repo, url: type == "Release" ? URL(string: "https://github.com/\(repo)/releases")! : url,
                updatedAt: Self.date(item["updated_at"]) ?? .now,
                detail: (item["reason"] as? String)?.replacingOccurrences(of: "_", with: " ")
            )
        }
        updateInbox(issues: nil, bots: nil)
    }

    private var lastIssues: [GHInboxItem] = []
    private var lastBots: [GHInboxItem] = []

    private func updateInbox(issues: [GHInboxItem]?, bots: [GHInboxItem]?) {
        if let issues { lastIssues = issues }
        if let bots { lastBots = bots }
        let next = (lastIssues + lastBots + notificationItems).sorted { $0.updatedAt > $1.updatedAt }
        if next != inbox { inbox = next }
    }

    // MARK: Parsing

    private static func date(_ value: Any?) -> Date? {
        guard let text = value as? String else { return nil }
        return ISO8601DateFormatter().date(from: text)
    }

    private static func parsePR(_ node: [String: Any]) -> GHPullRequest? {
        guard let id = node["id"] as? String, let number = node["number"] as? Int,
              let title = node["title"] as? String, let url = (node["url"] as? String).flatMap(URL.init(string:)),
              let repository = node["repository"] as? [String: Any], let repo = repository["nameWithOwner"] as? String
        else { return nil }
        let commit = ((node["commits"] as? [String: Any])?["nodes"] as? [[String: Any]])?.first?["commit"] as? [String: Any]
        let rollup = (commit?["statusCheckRollup"] as? [String: Any])?["state"] as? String
        return GHPullRequest(
            id: id, number: number, title: title, url: url, repo: repo,
            author: (node["author"] as? [String: Any])?["login"] as? String ?? "",
            branch: node["headRefName"] as? String ?? "",
            isDraft: node["isDraft"] as? Bool ?? false,
            checks: GHChecks(rollup: rollup),
            reviewDecision: node["reviewDecision"] as? String,
            hasConflicts: node["mergeable"] as? String == "CONFLICTING",
            mergeMethod: repository["viewerDefaultMergeMethod"] as? String ?? "MERGE",
            updatedAt: date(node["updatedAt"]) ?? .distantPast
        )
    }

    private static func parseInbox(_ node: [String: Any], kind: GHInboxItem.Kind) -> GHInboxItem? {
        guard let id = node["id"] as? String, let title = node["title"] as? String,
              let url = (node["url"] as? String).flatMap(URL.init(string:)),
              let repo = (node["repository"] as? [String: Any])?["nameWithOwner"] as? String
        else { return nil }
        return GHInboxItem(id: id, kind: kind, title: title, repo: repo, url: url,
                           updatedAt: date(node["updatedAt"]) ?? .distantPast,
                           detail: (node["number"] as? Int).map { "#\($0)" })
    }

    private static func parseRun(_ item: [String: Any], repo: String) -> GHRun? {
        guard let id = item["id"] as? Int, let url = (item["html_url"] as? String).flatMap(URL.init(string:)) else { return nil }
        return GHRun(
            id: id, repo: repo,
            name: item["name"] as? String ?? "Workflow",
            branch: item["head_branch"] as? String ?? "",
            status: item["status"] as? String ?? "completed",
            conclusion: item["conclusion"] as? String,
            url: url,
            actor: (item["actor"] as? [String: Any])?["login"] as? String ?? "",
            startedAt: date(item["run_started_at"]) ?? date(item["created_at"]) ?? .now,
            updatedAt: date(item["updated_at"]) ?? .now
        )
    }

    // MARK: Networking

    private func authorizedRequest(_ url: URL, method: String = "GET") throws -> URLRequest {
        guard let token else { throw GitHubError.notSignedIn }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("InterestingNotch", forHTTPHeaderField: "User-Agent")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        return request
    }

    private func rest(_ path: String, method: String = "GET", body: [String: Any]? = nil) async throws -> Any? {
        var request = try authorizedRequest(URL(string: "https://api.github.com/\(path)")!, method: method)
        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let cacheKey = method == "GET" ? path : nil
        if let cacheKey, let cached = etags[cacheKey] {
            request.setValue(cached.etag, forHTTPHeaderField: "If-None-Match")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        let http = response as? HTTPURLResponse
        let status = http?.statusCode ?? 0
        var body = data
        if status == 304, let cacheKey, let cached = etags[cacheKey] {
            body = cached.body
        } else if !(200..<300).contains(status) {
            let message = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["message"] as? String
            throw GitHubError.http(status, message)
        } else if let cacheKey, let etag = http?.value(forHTTPHeaderField: "ETag") {
            etags[cacheKey] = (etag, data)
        }
        return body.isEmpty ? nil : try? JSONSerialization.jsonObject(with: body)
    }

    private func graphQL(_ query: String, variables: [String: Any] = [:]) async throws -> [String: Any] {
        var request = try authorizedRequest(URL(string: "https://api.github.com/graphql")!, method: "POST")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["query": query, "variables": variables])
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        guard (200..<300).contains(status) else { throw GitHubError.http(status, json["message"] as? String) }
        let isMutation = query.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("mutation")
        if let errors = json["errors"] as? [[String: Any]], !errors.isEmpty,
           isMutation || json["data"] == nil || json["data"] is NSNull {
            throw GitHubError.http(status, errors.first?["message"] as? String)
        }
        return json["data"] as? [String: Any] ?? [:]
    }
}
