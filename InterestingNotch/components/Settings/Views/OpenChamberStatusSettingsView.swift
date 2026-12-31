//
//  OpenChamberStatusSettingsView.swift
//  InterestingNotch
//
//  Settings for the OpenChamber status widget: pin it, and choose whether
//  attention states show in the closed notch.
//

import Defaults
import SwiftUI

struct OpenChamberStatusSettingsView: View {
    var headerInfo: SettingsPageInfo? = nil
    @Default(.openChamberStatusShowInClosedNotch) private var showInClosedNotch

    static let widgetID = "openchamber-status"

    var body: some View {
        Form {
            if let headerInfo {
                SettingsHeaderSection(info: headerInfo)
            }

            Section {
                Toggle("Show status in the closed notch", isOn: $showInClosedNotch)
            } header: {
                Text("Display")
            } footer: {
                Text("Shows when an agent needs a decision, is running a tool or thinking, or has errored. "
                    + "The closed notch only shows those states, not idle.")
            }

            Section {
                Text("Status comes from the InterestingNotch hook for OpenCode. Add it to your OpenCode config "
                    + "under \"plugin\", pointing at the Tools/openchamber-status folder in the InterestingNotch repo.")
            } header: {
                Text("Setup")
            } footer: {
                Text("The hook writes to ~/Library/Application Support/InterestingNotch/openchamber-status/.")
            }
        }
        .navigationTitle(headerInfo?.title ?? "OpenChamber")
    }
}
