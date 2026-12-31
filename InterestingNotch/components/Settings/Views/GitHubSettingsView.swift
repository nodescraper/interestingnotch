//
//  GitHubSettingsView.swift
//  InterestingNotch
//
//  GitHub access token (classic, pasted in),
//  extra repositories to watch for CI, and notch alerts.
//

import Defaults
import SwiftUI

struct GitHubSettingsView: View {
    var headerInfo: SettingsPageInfo? = nil
    @ObservedObject private var engine = WidgetEngine.shared
    @Default(.githubExtraRepos) private var extraRepos
    @Default(.githubShowInClosedNotch) private var showInClosedNotch
    @Default(.githubAlerts) private var alerts
    @State private var newRepo = ""

    static let widgetID = "github"

    private var model: GitHubWidgetModel? {
        engine.widgets.first(where: { $0.id == Self.widgetID })?.interactiveRuntime as? GitHubWidgetModel
    }

    var body: some View {
        Form {
            if let headerInfo {
                SettingsHeaderSection(info: headerInfo)
            }

            if let model {
                AccountSection(model: model)
            } else {
                Section {
                    Text("Add the GitHub widget as a tab first (Settings → Tabs).")
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                ForEach(extraRepos, id: \.self) { repo in
                    HStack {
                        Text(repo)
                        Spacer()
                        Button(role: .destructive) {
                            extraRepos.removeAll { $0 == repo }
                        } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                    }
                }
                HStack {
                    TextField("Repository", text: $newRepo, prompt: Text("owner/repo"))
                        .onSubmit(addRepo)
                    Button("Add", action: addRepo)
                        .disabled(!newRepo.contains("/"))
                }
            } header: {
                Text("CI")
            } footer: {
                Text("Repositories with your open pull requests are watched automatically. Add others here, like your main app.")
            }

            Section {
                Toggle("Show running CI in the closed notch", isOn: $showInClosedNotch)
                Toggle("Alerts in the notch", isOn: $alerts)
            } header: {
                Text("Notch")
            } footer: {
                Text("Alerts: CI passed or failed on your branches, your PR approved or changes requested, a new review request.")
            }
        }
        .navigationTitle(headerInfo?.title ?? "GitHub")
    }

    private func addRepo() {
        var repo = newRepo.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = repo.range(of: "github.com/") { repo = String(repo[range.upperBound...]) }
        repo = repo.split(separator: "/").prefix(2).joined(separator: "/")
        guard repo.contains("/"), !extraRepos.contains(repo) else { return }
        extraRepos.append(repo)
        newRepo = ""
        Task { await model?.refresh() }
    }
}

private struct AccountSection: View {
    @ObservedObject var model: GitHubWidgetModel
    @State private var draft = ""
    @State private var checking = false

    /// GitHub's "new classic token" page with the needed scopes ticked.
    private let newTokenURL = URL(string: "https://github.com/settings/tokens/new?scopes=repo,notifications,read:org&description=InterestingNotch")!

    var body: some View {
        Section {
            if let login = model.login, model.isSignedIn {
                HStack {
                    Label("Signed in as \(login)", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                    Spacer()
                    Button("Sign Out") { model.signOut() }
                }
            } else {
                SecureField("Token", text: $draft, prompt: Text("ghp_…"))
                HStack {
                    if let error = model.errorMessage, !checking {
                        Text(error).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                    }
                    Spacer()
                    if checking { ProgressView().controlSize(.small) }
                    Button("Create Token…") { NSWorkspace.shared.open(newTokenURL) }
                    Button("Save") {
                        checking = true
                        Task {
                            await model.signIn(token: draft)
                            if model.isSignedIn { draft = "" }
                            checking = false
                        }
                    }
                    .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty || checking)
                }
            }
        } header: {
            Text("Account")
        } footer: {
            if !model.isSignedIn {
                Text("Click Create Token…, pick an expiration, click Generate token at the bottom, and paste it here. It needs a classic token with repo, notifications and read:org, so it can show private repos, re-run CI and merge. Stored privately in the app's own folder.")
            }
        }
    }
}
