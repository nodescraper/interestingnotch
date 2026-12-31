//
//  AboutView.swift
//  InterestingNotch
//
//  Created by Richard Kunkli on 07/08/2024.
//

import Sparkle
import SwiftUI

struct About: View {
    @State private var showBuildNumber = false
    let updaterController: SPUStandardUpdaterController

    private var versionText: String {
        let version = Bundle.main.releaseVersionNumber ?? "Unknown"
        guard showBuildNumber, let build = Bundle.main.buildVersionNumber else { return version }
        return "\(version) (\(build))"
    }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 8) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 72, height: 72)
                    Text("InterestingNotch")
                        .font(.title2.weight(.semibold))
                    Text("Version \(versionText)")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .onTapGesture {
                            withAnimation { showBuildNumber.toggle() }
                        }
                        .help("Click to show the build number")
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }

            UpdaterSettingsView(updater: updaterController.updater)

            Section {
                Link(destination: URL(string: "https://github.com/nodescraper/interestingnotch")!) {
                    LabeledContent("Source code") {
                        Image(systemName: "arrow.up.right.square")
                    }
                }
            } footer: {
                Text("InterestingNotch by NodeScraper.")
            }
        }
        .toolbar {
            CheckForUpdatesView(updater: updaterController.updater)
        }
        .navigationTitle(SettingsPage.about.info.title)
    }
}
