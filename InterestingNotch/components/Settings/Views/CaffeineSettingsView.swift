import KeyboardShortcuts
import SwiftUI

struct CaffeineSettings: View {
    @ObservedObject private var caffeineManager = CaffeineManager.shared
    @AppStorage("caffeineEnabled") private var caffeineEnabled = true
    @AppStorage("caffeineDefaultDuration") private var defaultDuration = 3600.0
    @AppStorage("caffeineDefaultMode") private var defaultModeRawValue = CaffeineManager.Mode.displayAwake.rawValue

    private var defaultModeBinding: Binding<CaffeineManager.Mode> {
        Binding(
            get: { CaffeineManager.Mode(rawValue: defaultModeRawValue) ?? .displayAwake },
            set: { defaultModeRawValue = $0.rawValue }
        )
    }

    var body: some View {
        Form {
            SettingsHeaderSection(info: SettingsPage.caffeine.info, isOn: $caffeineEnabled)

            if caffeineEnabled {
                Section {
                    Picker("Keep awake", selection: defaultModeBinding) {
                        Text("Mac and display").tag(CaffeineManager.Mode.displayAwake)
                        Text("Mac only").tag(CaffeineManager.Mode.systemAwake)
                    }
                    .disabled(caffeineManager.isActive)
                    Picker("Duration", selection: $defaultDuration) {
                        Text("15 minutes").tag(900.0)
                        Text("1 hour").tag(3600.0)
                        Text("2 hours").tag(7200.0)
                        Text("Until turned off").tag(0.0)
                    }
                } header: {
                    Text("Defaults")
                } footer: {
                    Text("Click the cup in the notch header to turn Caffeine on or off. Right-click it to choose a different duration.")
                }

                Section {
                    KeyboardShortcuts.Recorder("Turn Caffeine on or off", name: .caffeineToggle)
                } header: {
                    Text("Keyboard shortcut")
                }
            } else {
                SettingsOffNote(text: "Turn on Caffeine to add a cup button to the notch header.")
            }
        }
        .navigationTitle(SettingsPage.caffeine.info.title)
        .onChange(of: caffeineEnabled) {
            if !caffeineEnabled {
                caffeineManager.deactivate()
            }
        }
    }
}
