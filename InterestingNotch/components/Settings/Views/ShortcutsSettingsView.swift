//
//  ShortcutsSettingsView.swift
//  InterestingNotch
//
//  Created by Richard Kunkli on 07/08/2024.
//

import KeyboardShortcuts
import SwiftUI

struct Shortcuts: View {
    var body: some View {
        Form {
            SettingsHeaderSection(info: SettingsPage.shortcuts.info)

            Section {
                KeyboardShortcuts.Recorder("Open or close the notch", name: .toggleNotchOpen)
                KeyboardShortcuts.Recorder("Show a sneak peek", name: .toggleSneakPeek)
            } header: {
                Text("Notch")
            } footer: {
                Text("A sneak peek shows the playing track under the notch for a few seconds. Widget shortcuts are on each widget's page.")
            }
        }
        .navigationTitle(SettingsPage.shortcuts.info.title)
    }
}
