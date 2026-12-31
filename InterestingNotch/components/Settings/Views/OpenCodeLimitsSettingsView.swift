//
//  OpenCodeLimitsSettingsView.swift
//  InterestingNotch
//
//  Settings for the OpenCode Go usage widget: whether it surfaces in the
//  closed-notch display, how often to refresh, and which windows to show.
//

import Defaults
import SwiftUI

struct OpenCodeLimitsSettingsView: View {
    var headerInfo: SettingsPageInfo? = nil
    @Default(.openCodeLimitsShowInClosedNotch) private var showInClosedNotch
    @Default(.openCodeLimitsRefreshInterval) private var refreshInterval
    @Default(.openCodeLimitsShowWeekly) private var showWeekly
    @Default(.openCodeLimitsShowMonthly) private var showMonthly

    static let widgetID = "opencode-go-usage"

    var body: some View {
        Form {
            if let headerInfo {
                SettingsHeaderSection(info: headerInfo)
            }

            Section {
                Toggle("Show usage in the closed notch", isOn: $showInClosedNotch)
                Toggle("Show weekly usage", isOn: $showWeekly)
                Toggle("Show monthly usage", isOn: $showMonthly)
            } header: {
                Text("Display")
            } footer: {
                Text("The rolling 5-hour window is always shown.")
            }

            Section {
                Picker("Refresh every", selection: $refreshInterval) {
                    Text("30 seconds").tag(30)
                    Text("1 minute").tag(60)
                    Text("2 minutes").tag(120)
                    Text("5 minutes").tag(300)
                }
            } header: {
                Text("Updates")
            } footer: {
                Text("Usage comes from your OpenCode Go subscription, using the opencode-go API key "
                    + "in ~/.local/share/opencode/auth.json.")
            }
        }
        .navigationTitle(headerInfo?.title ?? "OpenCode Go")
    }
}
