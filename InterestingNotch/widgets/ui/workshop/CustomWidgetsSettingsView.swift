import AppKit
import SwiftUI

struct CustomWidgetsSettingsView: View {
    @AppStorage("customWidgetsEnabled") private var enabled = false
    @ObservedObject private var watcher = CustomPeekWatcher.shared
    @ObservedObject private var preferences = CustomPeekPreferences.shared

    var body: some View {
        Form {
            SettingsHeaderSection(info: SettingsPage.customWidgets.info, isOn: $enabled)
            if enabled {
                Section {
                    LabeledContent("Folder") {
                        Text(watcher.folderURL.path)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                    LabeledContent("Status") {
                        HStack(spacing: 6) {
                            Circle().fill(watcher.isWatching ? .green : .secondary).frame(width: 7, height: 7)
                            Text(watcher.isWatching ? "Watching" : "Not watching")
                        }
                    }
                    HStack {
                        Spacer()
                        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([watcher.folderURL]) }
                        Button("Rescan") { watcher.rescan() }
                    }
                } header: {
                    Text("Peek folder")
                } footer: {
                    Text("Add one JSON file per sneak peek to this folder. The file name is the peek's ID; delete the file to remove the peek.")
                }
            } else {
                SettingsOffNote(text: "Turn on to show sneak peeks from your own JSON files. This feature is in beta.")
            }
            if enabled && !watcher.parseErrors.isEmpty {
                Section("Errors") {
                    ForEach(watcher.parseErrors.keys.sorted(), id: \.self) { id in
                        LabeledContent(id) { Text(watcher.parseErrors[id] ?? "Unknown error").foregroundStyle(.red) }
                    }
                }
            }
            if enabled {
                Section {
                    if watcher.availablePeeks.isEmpty {
                        Text("No valid peek files yet.").foregroundStyle(.secondary)
                    } else {
                        ForEach(watcher.availablePeeks) { peek in
                            peekSettingsRow(peek)
                        }
                    }
                } header: {
                    Text("Peeks")
                } footer: {
                    Text("Persistent peeks stay until their file is removed or their duration ends. Pop-up peeks hide after the chosen time; the file stays for the next update.")
                }
            }
        }
        .navigationTitle(SettingsPage.customWidgets.info.title)
        .onAppear { syncWatcher(enabled) }
        .onChange(of: enabled) { _, value in syncWatcher(value) }
    }

    private func syncWatcher(_ enabled: Bool) { if enabled { watcher.enable() } else { watcher.disable() } }

    private func peekSettingsRow(_ peek: CustomPeek) -> some View {
        let preference = preferences.preference(for: peek)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                if let icon = peek.icon, !icon.isEmpty { Image(systemName: icon).foregroundStyle(peek.accent) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(peek.title).font(.headline)
                    Text(peek.id).font(.caption.monospaced()).foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("Enabled", isOn: enabledBinding(for: peek.id))
                    .labelsHidden()
            }
            HStack {
                Picker("Display", selection: displayModeBinding(for: peek.id)) {
                    ForEach(CustomPeekDisplayMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                if preference.displayMode == .popUp {
                    Stepper(value: popUpDurationBinding(for: peek.id), in: 1...60, step: 1) {
                        Text("\(Int(preference.popUpDuration)) sec")
                            .monospacedDigit()
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func enabledBinding(for id: String) -> Binding<Bool> {
        Binding(
            get: { preference(for: id).isEnabled },
            set: { newValue in
                var updatedPreference = preference(for: id)
                updatedPreference.isEnabled = newValue
                preferences.update(updatedPreference, for: id)
            }
        )
    }

    private func displayModeBinding(for id: String) -> Binding<CustomPeekDisplayMode> {
        Binding(
            get: { preference(for: id).displayMode },
            set: { newValue in
                var updatedPreference = preference(for: id)
                updatedPreference.displayMode = newValue
                preferences.update(updatedPreference, for: id)
            }
        )
    }

    private func popUpDurationBinding(for id: String) -> Binding<TimeInterval> {
        Binding(
            get: { preference(for: id).popUpDuration },
            set: { newValue in
                var updatedPreference = preference(for: id)
                updatedPreference.popUpDuration = newValue
                preferences.update(updatedPreference, for: id)
            }
        )
    }

    private func preference(for id: String) -> CustomPeekPreference {
        guard let peek = watcher.availablePeeks.first(where: { $0.id == id }) else {
            return preferences.preference(for: id)
        }
        return preferences.preference(for: peek)
    }
}
