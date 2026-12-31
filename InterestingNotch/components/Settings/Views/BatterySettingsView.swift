//
//  BatterySettingsView.swift
//  InterestingNotch
//
//  Created by Richard Kunkli on 07/08/2024.
//

import Defaults
import SwiftUI

struct Charge: View {
    @Default(.showBatteryIndicator) private var showBatteryIndicator

    var body: some View {
        Form {
            SettingsHeaderSection(info: SettingsPage.battery.info)

            Section {
                Defaults.Toggle(key: .showBatteryIndicator) {
                    Text("Show battery")
                }
                if showBatteryIndicator {
                    Defaults.Toggle(key: .showBatteryPercentage) {
                        Text("Show percentage")
                    }
                    Defaults.Toggle(key: .showPowerStatusIcons) {
                        Text("Show charging icons")
                    }
                }
            } header: {
                Text("Notch header")
            }

            Section {
                Defaults.Toggle(key: .showPowerStatusNotifications) {
                    Text("Alert when charging starts or stops")
                }
            } header: {
                Text("Alerts")
            }
        }
        .navigationTitle(SettingsPage.battery.info.title)
        .onAppear {
            Task { @MainActor in
                await XPCHelperClient.shared.isAccessibilityAuthorized()
            }
        }
    }
}
