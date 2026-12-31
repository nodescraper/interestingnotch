//
//  AdvancedSettingsView.swift
//  InterestingNotch
//
//  Created by Richard Kunkli on 07/08/2024.
//

import Defaults
import SwiftUI

struct Advanced: View {
    var body: some View {
        Form {
            SettingsHeaderSection(info: SettingsPage.advanced.info)

            Section {
                Defaults.Toggle(key: .normalizeGestureDirection) {
                    Text("Ignore natural scrolling for gestures")
                }
            } header: {
                Text("Interaction")
            }

            Section {
                Defaults.Toggle(key: .showOnLockScreen) {
                    Text("Show on the lock screen")
                }
                Defaults.Toggle(key: .hideFromScreenRecording) {
                    Text("Hide from screenshots and recordings")
                }
                Defaults.Toggle(key: .hideNonNotchedFromMissionControl) {
                    Text("Hide on displays without a notch in Mission Control")
                }
                Defaults.Toggle(key: .hideTitleBar) {
                    Text("Hide title bar")
                }
            } header: {
                Text("Visibility")
            }
        }
        .navigationTitle(SettingsPage.advanced.info.title)
    }
}
