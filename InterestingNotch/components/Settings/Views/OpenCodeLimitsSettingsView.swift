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
    @Default(.pinnedWidgetIDs) private var pinnedWidgetIDs
    @Default(.openCodeLimitsShowInClosedNotch) private var showInClosedNotch
    @Default(.openCodeLimitsRefreshInterval) private var refreshInterval
    @Default(.openCodeLimitsShowWeekly) private var showWeekly
    @Default(.openCodeLimitsShowMonthly) private var showMonthly

    private static let widgetID = "opencode-go-usage"

    var body: some View {
        Form {
            Section {
                let isPinned = WidgetPinStore.isPinned(Self.widgetID, in: pinnedWidgetIDs)
                Button(isPinned ? "Unpin OpenCode Go widget" : "Pin OpenCode Go widget") {
                    pinnedWidgetIDs = WidgetPinStore.toggle(Self.widgetID, in: pinnedWidgetIDs)
                }
                Toggle("Show usage in the closed notch", isOn: $showInClosedNotch)
            } header: {
                Text("OpenCode Go Widget")
            }

            Section {
                Picker("Refresh every", selection: $refreshInterval) {
                    Text("30 seconds").tag(30)
                    Text("1 minute").tag(60)
                    Text("2 minutes").tag(120)
                    Text("5 minutes").tag(300)
                }
                Toggle("Show weekly usage", isOn: $showWeekly)
                Toggle("Show monthly usage", isOn: $showMonthly)
            } header: {
                Text("Options")
            } footer: {
                Text("Usage comes from your OpenCode Go subscription via the opencode-go API key "
                    + "stored in ~/.local/share/opencode/auth.json.")
                Text("The rolling 5-hour window is always shown.")
            }
        }
    }
}
