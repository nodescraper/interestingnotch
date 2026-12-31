//
//  WebcamSettingsView.swift
//  InterestingNotch
//
//  Created by Anmol Malhotra on 2026-02-24.
//

import AVFoundation
import SwiftUI
import Defaults

struct MirrorSettings: View {
    @Default(.showMirror) private var showMirror
    @Default(.isMirrored) private var isMirrored
    @Default(.mirrorShape) private var mirrorShape
    @ObservedObject private var webcamManager = WebcamManager.shared

    var body: some View {
        let hasCamera = checkVideoInput()
        Form {
            SettingsHeaderSection(
                info: SettingsPage.mirror.info,
                isOn: $showMirror,
                isSwitchDisabled: !hasCamera
            )

            if !hasCamera {
                SettingsOffNote(text: "No camera found. Connect a camera to use Mirror.")
            } else if showMirror {
                Section {
                    Picker("Camera", selection: Binding(
                        get: { webcamManager.selectedCameraID },
                        set: { webcamManager.setSelectedCamera(id: $0) }
                    )) {
                        Text("Automatic")
                            .tag(nil as String?)
                        ForEach(webcamManager.availableCameras, id: \.uniqueID) { camera in
                            Text(camera.localizedName)
                                .tag(Optional(camera.uniqueID))
                        }
                    }
                    Picker("Shape", selection: $mirrorShape) {
                        Text("Circle")
                            .tag(MirrorShapeEnum.circle)
                        Text("Rounded square")
                            .tag(MirrorShapeEnum.rectangle)
                    }
                    Defaults.Toggle(key: .isMirrored) {
                        Text("Flip horizontally")
                    }
                } header: {
                    Text("Camera")
                }
            } else {
                SettingsOffNote(text: "Turn on Mirror to add a camera button to the notch header.")
            }
        }
        .navigationTitle(SettingsPage.mirror.info.title)
        .onAppear {
            webcamManager.checkCameraAvailability()
        }
    }

    private func checkVideoInput() -> Bool {
        AVCaptureDevice.default(for: .video) != nil
    }
}
