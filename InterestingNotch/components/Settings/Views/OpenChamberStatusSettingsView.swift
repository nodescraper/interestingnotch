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
    @Default(.pinnedWidgetIDs) private var pinnedWidgetIDs
    @Default(.openChamberStatusShowInClosedNotch) private var showInClosedNotch

    private static let widgetID = "openchamber-status"

    var body: some View {
        Form {
            Section {
                let isPinned = WidgetPinStore.isPinned(Self.widgetID, in: pinnedWidgetIDs)
                Button(isPinned ? "Unpin OpenChamber widget" : "Pin OpenChamber widget") {
                    pinnedWidgetIDs = WidgetPinStore.toggle(Self.widgetID, in: pinnedWidgetIDs)
                }
                Toggle("Show status in the closed notch", isOn: $showInClosedNotch)
            } header: {
                Text("OpenChamber Widget")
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
    }
}
