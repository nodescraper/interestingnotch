//
//  OSDSettingsView.swift
//  InterestingNotch
//
//  Created by Alexander on 2026-02-07.
//

import SwiftUI
import Defaults
import CoreGraphics
import AppKit

struct OSDSettings: View {
    // Defaults-backed storage
    @Default(.osdReplacement) private var osdReplacementDefault
    @Default(.showOpenNotchOSD) private var showOpenNotchOSDDefault
    @Default(.optionKeyAction) private var optionKeyActionDefault
    @Default(.osdBrightnessSource) private var osdBrightnessSourceDefault
    @Default(.osdVolumeSource) private var osdVolumeSourceDefault
    @State private var isAccessibilityAuthorized = false
    @State private var menuBarBrightnessSupported = true

    private var sourcesFooter: String {
        var notes: [String] = []
        switch osdBrightnessSourceDefault {
        case .builtin:
            notes.append("Built-in brightness supports Apple displays only.")
        case .betterDisplay where !BetterDisplayManager.shared.isBetterDisplayAvailable:
            notes.append("BetterDisplay isn't running.")
        case .lunar where !LunarManager.shared.isLunarAvailable:
            notes.append("Lunar isn't running.")
        default:
            break
        }
        if osdVolumeSourceDefault == .betterDisplay && osdBrightnessSourceDefault != .betterDisplay
            && !BetterDisplayManager.shared.isBetterDisplayAvailable {
            notes.append("BetterDisplay isn't running.")
        }
        notes.append("BetterDisplay and Lunar need their apps installed and running. The keyboard backlight always uses the built-in source.")
        return notes.joined(separator: " ")
    }

    var body: some View {
        Form {
            SettingsHeaderSection(info: SettingsPage.osd.info, isOn: $osdReplacementDefault)

            if osdReplacementDefault && !isAccessibilityAuthorized {
                Section {
                    HStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.yellow)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Accessibility access needed")
                            Text("InterestingNotch needs Accessibility access to replace the system volume and brightness indicators.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Allow access…") {
                            Task {
                                let granted = await SystemPermissionManager.shared.requestAccessibilityAccess()
                                if !granted {
                                    SystemPermissionManager.shared.openSettings(.accessibility)
                                }
                                await MainActor.run {
                                    isAccessibilityAuthorized = granted
                                }
                            }
                        }
                    }
                }
            }

            if osdReplacementDefault {
                Section {
                    Defaults.Toggle(key: .inlineOSD) {
                        Text("Show inside the closed notch")
                    }
                    Defaults.Toggle(key: .showClosedNotchOSDPercentage) {
                        Text("Show percentage in the closed notch")
                    }
                    Defaults.Toggle(key: .showOpenNotchOSD) {
                        Text("Show in the open notch")
                    }
                    if showOpenNotchOSDDefault {
                        Defaults.Toggle(key: .showOpenNotchOSDPercentage) {
                            Text("Show percentage in the open notch")
                        }
                    }
                } header: {
                    Text("Where to show")
                }

                Section {
                    Defaults.Toggle(key: .enableGradient) {
                        Text("Gradient fill")
                    }
                    Defaults.Toggle(key: .systemEventIndicatorUseAccent) {
                        Text("Use the accent color")
                    }
                    Defaults.Toggle(key: .systemEventIndicatorShadow) {
                        Text("Shadow")
                    }
                } header: {
                    Text("Style")
                }

                Section {
                    Picker("Brightness", selection: $osdBrightnessSourceDefault) {
                        ForEach(OSDControlSource.allCases) { source in
                            Text(source.localizedString).tag(source)
                        }
                    }
                    Picker("Volume", selection: $osdVolumeSourceDefault) {
                        // Lunar can't control volume.
                        ForEach(OSDControlSource.allCases.filter { $0 != .lunar }) { source in
                            Text(source.localizedString).tag(source)
                        }
                    }
                    LabeledContent("Keyboard backlight") {
                        Text(OSDControlSource.builtin.localizedString)
                    }
                } header: {
                    Text("Sources")
                } footer: {
                    Text(sourcesFooter)
                }

                Section {
                    Picker("Option (⌥) with media keys", selection: $optionKeyActionDefault) {
                        ForEach(OptionKeyAction.allCases) { action in
                            Text(action.localizedString).tag(action)
                        }
                    }
                } header: {
                    Text("Keyboard")
                } footer: {
                    Text("Choose what happens when you hold Option while pressing a volume or brightness key.")
                }
            } else {
                SettingsOffNote(text: "Turn on to replace the system volume and brightness indicators with the notch.")
            }
        }
        .navigationTitle(SettingsPage.osd.info.title)
        .accentColor(.effectiveAccent)
        .task(id: osdReplacementDefault) {
            while !Task.isCancelled {
                isAccessibilityAuthorized = await XPCHelperClient.shared.isAccessibilityAuthorized()
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .accessibilityAuthorizationChanged)) { notif in
            Task {
                isAccessibilityAuthorized = await XPCHelperClient.shared.isAccessibilityAuthorized()
            }
        }
        .task(id: osdBrightnessSourceDefault) {
            if osdBrightnessSourceDefault == .builtin {
                if let displayID = await XPCHelperClient.shared.displayIDForBrightness() {
                    let menuID = NSScreen.main?.cgDisplayID ?? CGMainDisplayID()
                    menuBarBrightnessSupported = (displayID == menuID)
                } else {
                    menuBarBrightnessSupported = false
                }
            } else {
                menuBarBrightnessSupported = true
            }
        }

    }
}

#Preview {
    OSDSettings()
        .frame(width: 500, height: 600)
}
