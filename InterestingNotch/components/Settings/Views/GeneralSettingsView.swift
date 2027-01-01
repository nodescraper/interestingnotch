//
//  GeneralSettingsView.swift
//  InterestingNotch
//
//  Created by Richard Kunkli on 07/08/2024.
//

import Defaults
import LaunchAtLogin
import SwiftUI

struct GeneralSettings: View {
    @State private var showLanguageRestartAlert = false
    // Read the one value this page needs instead of observing the coordinator:
    // it changes with every notch activity, and SwiftUI leaks observation
    // trackers each time the segmented picker below is laid out again.
    @AppStorage("openLastTabByDefault") private var openLastTabByDefault = false

    @Default(.appLanguage) var appLanguage
    @Default(.gestureSensitivity) var gestureSensitivity
    @Default(.minimumHoverDuration) var minimumHoverDuration
    @Default(.enableGestures) var enableGestures
    @Default(.openNotchOnHover) var openNotchOnHover
    @Default(.showPinButton) var showPinButton
    @Default(.pinNotchOpen) var pinNotchOpen
    @Default(.enableOpeningAnimation) var enableOpeningAnimation
    @Default(.animationSpeedMultiplier) var animationSpeedMultiplier

    var body: some View {
        Form {
            SettingsHeaderSection(info: SettingsPage.general.info)

            Section {
                LaunchAtLogin.Toggle {
                    Text("Open at login")
                }
                Toggle("Show in menu bar", isOn: Binding(
                    get: { Defaults[.menubarIcon] },
                    set: { Defaults[.menubarIcon] = $0 }
                ))
                Picker("Language", selection: $appLanguage) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.displayName).tag(language)
                    }
                }
                .onChange(of: appLanguage) {
                    appLanguage.applyAppleLanguagesOverride()
                    showLanguageRestartAlert = true
                }
            } header: {
                Text("App")
            }

            Section {
                Defaults.Toggle(key: .openNotchOnHover) {
                    Text("Open on hover")
                }
                if openNotchOnHover {
                    Slider(value: $minimumHoverDuration, in: 0...1, step: 0.1) {
                        LabeledContent("Hover delay") {
                            Text("\(minimumHoverDuration, specifier: "%.1f") s")
                                .monospacedDigit()
                        }
                    }
                    .onChange(of: minimumHoverDuration) {
                        NotificationCenter.default.post(
                            name: Notification.Name.notchHeightChanged, object: nil)
                    }
                }
                Toggle("Reopen the last tab", isOn: Binding(
                    get: { openLastTabByDefault },
                    set: { InterestingViewCoordinator.shared.openLastTabByDefault = $0 }
                ))
                Defaults.Toggle(key: .enableHaptics) {
                    Text("Haptic feedback")
                }
                Toggle("Animate opening and closing", isOn: $enableOpeningAnimation)
                if enableOpeningAnimation {
                    Slider(value: $animationSpeedMultiplier, in: 0.1...2.01, step: 0.1) {
                        LabeledContent("Animation speed") {
                            Text("\(animationSpeedMultiplier, specifier: "%.1f")×")
                                .monospacedDigit()
                        }
                    }
                }
            } header: {
                Text("Opening and closing")
            }

            Section {
                Defaults.Toggle(key: .showPinButton) {
                    Text("Pin button")
                }
                Defaults.Toggle(key: .settingsIconInNotch) {
                    Text("Settings button")
                }
            } header: {
                Text("Header buttons")
            } footer: {
                Text("The pin button keeps the notch open until you unpin it. Mirror and Caffeine have their own pages.")
            }

            Section {
                Defaults.Toggle(key: .enableGestures) {
                    Text("Swipe to open and close")
                }
                .disabled(!openNotchOnHover)
                if enableGestures {
                    Defaults.Toggle(key: .enableHorizontalMediaGestures) {
                        Text("Swipe sideways to change track")
                    }
                    Picker("Sensitivity", selection: $gestureSensitivity) {
                        Text("High").tag(CGFloat(100))
                        Text("Medium").tag(CGFloat(200))
                        Text("Low").tag(CGFloat(300))
                    }
                    .pickerStyle(.segmented)
                }
            } header: {
                Text("Trackpad gestures")
            } footer: {
                Text("Swipe down with two fingers on the notch to open it and up to close it. Always on when “Open on hover” is off.")
            }
        }
        .navigationTitle(SettingsPage.general.info.title)
        .onChange(of: openNotchOnHover) {
            if !openNotchOnHover {
                enableGestures = true
            }
        }
        .onChange(of: showPinButton) {
            if !showPinButton {
                pinNotchOpen = false
            }
        }
        .alert("Restart to change the language", isPresented: $showLanguageRestartAlert) {
            Button("Later", role: .cancel) {}
            Button("Restart now") {
                ApplicationRelauncher.restart()
            }
        } message: {
            Text("InterestingNotch needs to restart to use the new language.")
        }
    }
}

struct DisplaySettings: View {
    @State private var screens: [(uuid: String, name: String)] = NSScreen.screens.compactMap { screen in
        guard let uuid = screen.displayUUID else { return nil }
        return (uuid, screen.localizedName)
    }
    @ObservedObject var coordinator = InterestingViewCoordinator.shared

    @Default(.nonNotchHeight) var nonNotchHeight
    @Default(.nonNotchHeightMode) var nonNotchHeightMode
    @Default(.notchHeight) var notchHeight
    @Default(.notchHeightMode) var notchHeightMode
    @Default(.showOnAllDisplays) var showOnAllDisplays
    @Default(.enabledDisplayUUIDs) var enabledDisplayUUIDs
    @Default(.automaticallySwitchDisplay) var automaticallySwitchDisplay

    var body: some View {
        Form {
            SettingsHeaderSection(info: SettingsPage.displays.info)

            Section {
                Defaults.Toggle(key: .showOnAllDisplays) {
                    Text("Show on all displays")
                }
                .onChange(of: showOnAllDisplays) {
                    if !showOnAllDisplays && enabledDisplayUUIDs.isEmpty {
                        enabledDisplayUUIDs = [coordinator.preferredScreenUUID].compactMap { $0 }
                    }
                    notifyDisplaySelectionChanged()
                }
                if !showOnAllDisplays {
                    ForEach(screens, id: \.uuid) { screen in
                        Toggle(isOn: displayBinding(for: screen.uuid)) {
                            Label(screen.name, systemImage: "display")
                        }
                    }
                    Picker("Preferred display", selection: $coordinator.preferredScreenUUID) {
                        ForEach(screens, id: \.uuid) { screen in
                            Text(screen.name).tag(screen.uuid as String?)
                        }
                    }
                    Defaults.Toggle(key: .automaticallySwitchDisplay) {
                        Text("Follow the active display")
                    }
                    .onChange(of: automaticallySwitchDisplay) {
                        NotificationCenter.default.post(
                            name: Notification.Name.automaticallySwitchDisplayChanged, object: nil)
                    }
                }
            } header: {
                Text("Displays")
            } footer: {
                if !showOnAllDisplays {
                    Text("If no display is selected, the notch appears on the preferred display.")
                }
            }

            Section {
                Picker("On displays with a notch", selection: $notchHeightMode) {
                    Text("Match the notch")
                        .tag(WindowHeightMode.matchRealNotchSize)
                    Text("Match the menu bar")
                        .tag(WindowHeightMode.matchMenuBar)
                    Text("Custom")
                        .tag(WindowHeightMode.custom)
                }
                .onChange(of: notchHeightMode) {
                    switch notchHeightMode {
                    case .matchRealNotchSize:
                        notchHeight = getRealNotchHeight()
                    case .matchMenuBar:
                        notchHeight = getMenuBarHeight(hasNotch: true)
                    case .custom:
                        notchHeight = 38
                    }
                    NotificationCenter.default.post(
                        name: Notification.Name.notchHeightChanged, object: nil)
                }
                if notchHeightMode == .custom {
                    Slider(value: $notchHeight, in: 15...45, step: 1) {
                        LabeledContent("Height") {
                            Text("\(notchHeight, specifier: "%.0f") pt").monospacedDigit()
                        }
                    }
                    .onChange(of: notchHeight) {
                        NotificationCenter.default.post(
                            name: Notification.Name.notchHeightChanged, object: nil)
                    }
                }

                Picker("On other displays", selection: $nonNotchHeightMode) {
                    Text("Match the menu bar")
                        .tag(WindowHeightMode.matchMenuBar)
                    Text("Custom")
                        .tag(WindowHeightMode.custom)
                }
                .onChange(of: nonNotchHeightMode) {
                    switch nonNotchHeightMode {
                    case .matchMenuBar:
                        nonNotchHeight = getMenuBarHeight(hasNotch: false)
                    case .matchRealNotchSize, .custom:
                        nonNotchHeight = 23
                    }
                    NotificationCenter.default.post(
                        name: Notification.Name.notchHeightChanged, object: nil)
                }
                if nonNotchHeightMode == .custom {
                    // Skips 1–14: the value jumps from 0 (hidden) straight to 15.
                    let sliderValue = Binding<Double>(
                        get: { nonNotchHeight == 0 ? 0 : nonNotchHeight - 14 },
                        set: { newValue in
                            let oldValue = nonNotchHeight
                            nonNotchHeight = newValue == 0 ? 0 : newValue + 14
                            if oldValue != nonNotchHeight {
                                NotificationCenter.default.post(
                                    name: Notification.Name.notchHeightChanged, object: nil)
                            }
                        }
                    )
                    Slider(value: sliderValue, in: 0...26, step: 1) {
                        LabeledContent("Height") {
                            Text(nonNotchHeight == 0 ? "Hidden" : "\(Int(nonNotchHeight)) pt").monospacedDigit()
                        }
                    }
                }
            } header: {
                Text("Closed notch height")
            }
        }
        .navigationTitle(SettingsPage.displays.info.title)
        .onChange(of: NSScreen.screens) {
            screens = NSScreen.screens.compactMap { screen in
                guard let uuid = screen.displayUUID else { return nil }
                return (uuid, screen.localizedName)
            }
        }
    }

    private func displayBinding(for uuid: String) -> Binding<Bool> {
        Binding(
            get: { enabledDisplayUUIDs.contains(uuid) },
            set: { enabled in
                if enabled {
                    if !enabledDisplayUUIDs.contains(uuid) {
                        enabledDisplayUUIDs.append(uuid)
                    }
                } else {
                    enabledDisplayUUIDs.removeAll { $0 == uuid }
                }
                notifyDisplaySelectionChanged()
            }
        )
    }

    private func notifyDisplaySelectionChanged() {
        NotificationCenter.default.post(
            name: Notification.Name.showOnAllDisplaysChanged, object: nil)
    }
}
