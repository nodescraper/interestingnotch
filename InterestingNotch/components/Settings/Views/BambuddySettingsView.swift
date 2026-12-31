//
//  BambuddySettingsView.swift
//  InterestingNotch
//
//  Settings for the Bambuddy printers widget: server address, API key (kept
//  in the Keychain), alerts, closed-notch display and refresh rate.
//

import Defaults
import SwiftUI

struct BambuddySettingsView: View {
    var headerInfo: SettingsPageInfo? = nil
    @ObservedObject private var engine = WidgetEngine.shared
    @Default(.bambuddyURL) private var url
    @Default(.bambuddyAlerts) private var alerts
    @Default(.bambuddyShowInClosedNotch) private var showInClosedNotch
    @Default(.bambuddyRefreshInterval) private var refreshInterval

    @State private var draftURL = ""
    @State private var draftKey = ""
    @State private var hasSavedKey = BambuddyKeychain.read() != nil
    @State private var testResult: String?
    @State private var testing = false

    static let widgetID = "bambuddy"

    private var model: BambuddyWidgetModel? {
        engine.widgets.first(where: { $0.id == Self.widgetID })?.interactiveRuntime as? BambuddyWidgetModel
    }

    var body: some View {
        Form {
            if let headerInfo {
                SettingsHeaderSection(info: headerInfo)
            }

            Section {
                TextField("Address", text: $draftURL, prompt: Text("http://192.168.1.223:8000"))
                SecureField("API key", text: $draftKey, prompt: Text(hasSavedKey ? "Saved – type to replace" : "bb_…"))
                HStack {
                    if let testResult {
                        Text(testResult)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    Spacer()
                    if testing { ProgressView().controlSize(.small) }
                    Button("Save & Connect", action: save)
                        .disabled(draftURL.trimmingCharacters(in: .whitespaces).isEmpty || (!hasSavedKey && draftKey.isEmpty))
                }
            } header: {
                Text("Server")
            } footer: {
                Text("Create a key in Bambuddy → Settings → API Keys with the Read Status permission. The key is stored privately in the app’s own folder.")
            }

            Section {
                Toggle("Alert in the notch when a print finishes, pauses, stops or fails", isOn: $alerts)
                Toggle("Show running prints in the closed notch", isOn: $showInClosedNotch)
                Picker("Refresh every", selection: $refreshInterval) {
                    Text("5 seconds").tag(5)
                    Text("10 seconds").tag(10)
                    Text("30 seconds").tag(30)
                    Text("1 minute").tag(60)
                }
            } header: {
                Text("Display")
            }
        }
        .navigationTitle(headerInfo?.title ?? "Bambuddy")
        .onAppear { draftURL = url }
    }

    private func save() {
        url = draftURL.trimmingCharacters(in: .whitespacesAndNewlines)
        var newKey: String?
        if !draftKey.isEmpty {
            newKey = draftKey
            hasSavedKey = BambuddyKeychain.save(draftKey)
            draftKey = ""
        }
        model?.updateCredentials(apiKey: newKey)
        testing = true
        testResult = nil
        Task {
            await model?.refreshNow()
            testing = false
            if let error = model?.errorMessage {
                testResult = error
            } else if let count = model?.snapshot?.printers.count {
                testResult = "Connected · \(count) printer\(count == 1 ? "" : "s")"
            } else {
                testResult = "Add the Bambuddy widget as a tab to connect."
            }
        }
    }
}
