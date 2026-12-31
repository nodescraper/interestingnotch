//
//  MediaSettingsView.swift
//  InterestingNotch
//
//  Created by Richard Kunkli on 07/08/2024.
//

import Defaults
import SwiftUI

struct Media: View {
    @Default(.waitInterval) var waitInterval
    @Default(.mediaController) var mediaController
    @ObservedObject var coordinator = InterestingViewCoordinator.shared
    @Default(.hideNotchOption) var hideNotchOption
    @Default(.enableSneakPeek) private var enableSneakPeek
    @Default(.sneakPeekStyles) var sneakPeekStyles

    @Default(.enableLyrics) var enableLyrics
    @Default(.sliderColor) var sliderColor

    var body: some View {
        Form {
            SettingsHeaderSection(info: SettingsPage.media.info)

            Section {
                Picker("Music source", selection: $mediaController) {
                    ForEach(availableMediaControllers) { controller in
                        Text(controller.localizedString).tag(controller)
                    }
                }
                .onChange(of: mediaController) { _, _ in
                    NotificationCenter.default.post(
                        name: Notification.Name.mediaControllerChanged,
                        object: nil
                    )
                }
            } header: {
                Text("Source")
            } footer: {
                if MusicManager.shared.isNowPlayingDeprecated {
                    HStack(spacing: 4) {
                        Text("YouTube Music needs")
                        Link("Pear Desktop", destination: URL(string: "https://github.com/pear-devs/pear-desktop")!)
                        Text("to be installed.")
                    }
                } else {
                    Text("Now Playing works with every media app.")
                }
            }

            Section {
                Toggle("Show in the closed notch", isOn: $coordinator.musicLiveActivityEnabled.animation())
                Toggle("Sneak peek when the track changes", isOn: $enableSneakPeek)
                if enableSneakPeek {
                    Picker("Sneak peek style", selection: $sneakPeekStyles) {
                        ForEach(SneakPeekStyle.allCases) { style in
                            Text(style.localizedString).tag(style)
                        }
                    }
                }
                Stepper(value: $waitInterval, in: 0...10, step: 1) {
                    LabeledContent("Hide after pausing") {
                        Text("\(Int(waitInterval)) s").monospacedDigit()
                    }
                }
                Picker("In full screen", selection: $hideNotchOption) {
                    Text("Hide for all apps").tag(HideNotchOption.always)
                    Text("Hide for the media app only").tag(HideNotchOption.nowPlayingOnly)
                    Text("Never hide").tag(HideNotchOption.never)
                }
            } header: {
                Text("Live activity")
            } footer: {
                Text("The live activity shows the playing track around the closed notch.")
            }

            Section {
                MusicSlotConfigurationView()
                Defaults.Toggle(key: .enableLyrics) {
                    Text("Show lyrics under the artist")
                }
            } header: {
                Text("Controls")
            } footer: {
                Text("Choose the buttons in the player. Volume expands when you use it.")
            }

            Section {
                Defaults.Toggle(key: .playerColorTinting) {
                    Text("Tint the player with the album colors")
                }
                Defaults.Toggle(key: .lightingEffect) {
                    Text("Glow behind the album art")
                }
                Defaults.Toggle(key: .coloredSpectrogram) {
                    Text("Colored spectrogram")
                }
                Defaults.Toggle(key: .realtimeAudioWaveform) {
                    Text("Live audio waveform")
                }
                .disabled(!realtimeAudioWaveformSupported)
                Picker("Progress bar color", selection: $sliderColor) {
                    ForEach(SliderColorEnum.allCases, id: \.self) { option in
                        Text(option.localizedString)
                    }
                }
            } header: {
                Text("Player")
            } footer: {
                Text(realtimeAudioWaveformSupported
                     ? "The live waveform analyses the playing app's audio. It needs audio capture permission and uses a little more CPU."
                     : "The live waveform requires macOS 14.2 or later.")
            }
        }
        .navigationTitle(SettingsPage.media.info.title)
    }

    private var realtimeAudioWaveformSupported: Bool {
        if #available(macOS 14.2, *) {
            return true
        }
        return false
    }

    // Only show controller options that are available on this macOS version
    private var availableMediaControllers: [MediaControllerType] {
        if MusicManager.shared.isNowPlayingDeprecated {
            return MediaControllerType.allCases.filter { $0 != .nowPlaying }
        } else {
            return MediaControllerType.allCases
        }
    }
}
