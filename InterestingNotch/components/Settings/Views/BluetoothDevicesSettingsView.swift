//
//  BluetoothDevicesSettingsView.swift
//  InterestingNotch
//

import Defaults
import SwiftUI

struct BluetoothDevicesSettingsView: View {
    @ObservedObject private var monitor = BluetoothDeviceMonitor.shared
    @Default(.bluetoothNotificationsEnabled) private var notificationsEnabled
    @Default(.bluetoothNotificationDeviceAddresses) private var selectedAddresses
    @Default(.bluetoothConnectedNotifications) private var showConnected
    @Default(.bluetoothDisconnectedNotifications) private var showDisconnected
    @Default(.bluetoothNotificationDuration) private var duration

    var body: some View {
        Form {
            SettingsHeaderSection(info: SettingsPage.bluetooth.info, isOn: $notificationsEnabled)

            if notificationsEnabled {
                Section {
                    if monitor.devices.isEmpty {
                        Text("No paired devices. Pair a device in System Settings, then refresh.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(monitor.devices) { device in
                            deviceRow(device)
                        }
                    }
                } header: {
                    HStack {
                        Text("Devices")
                        Spacer()
                        Button("Refresh") {
                            monitor.refreshDevices()
                        }
                        .buttonStyle(.borderless)
                        .font(.caption)
                    }
                } footer: {
                    Text("Choose the devices that show an alert in the notch.")
                }

                Section {
                    Toggle("When a device connects", isOn: $showConnected)
                    Toggle("When a device disconnects", isOn: $showDisconnected)
                    Stepper(value: $duration, in: 1...15, step: 1) {
                        LabeledContent("Show for") {
                            Text("\(Int(duration)) s")
                                .monospacedDigit()
                        }
                    }
                } header: {
                    Text("Alerts")
                } footer: {
                    Text("InterestingNotch is told about connection changes by macOS; it doesn't scan in the background.")
                }
            } else {
                SettingsOffNote(text: "Turn on to see an alert when a Bluetooth device connects or disconnects.")
            }
        }
        .navigationTitle(SettingsPage.bluetooth.info.title)
        .onAppear {
            monitor.refreshDevices()
            syncMonitoring()
        }
        .onChange(of: notificationsEnabled) { _, _ in
            syncMonitoring()
        }
        .onChange(of: selectedAddresses) { _, _ in
            monitor.refreshDevices()
        }
    }

    private func deviceRow(_ device: BluetoothDeviceSnapshot) -> some View {
        HStack(spacing: 12) {
            Toggle(isOn: selectionBinding(for: device.address)) {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(device.name)
                        Text(device.isConnected ? "Connected" : "Disconnected")
                            .font(.caption)
                            .foregroundStyle(device.isConnected ? Color.green : Color.secondary)
                    }
                } icon: {
                    Image(systemName: device.symbolName)
                        .frame(width: 20)
                }
            }

            Menu {
                Button("Preview connected alert") {
                    monitor.preview(device: device, connected: true)
                }
                Button("Preview disconnected alert") {
                    monitor.preview(device: device, connected: false)
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
    }

    private func selectionBinding(for address: String) -> Binding<Bool> {
        Binding(
            get: { selectedAddresses.contains(address) },
            set: { selected in
                if selected {
                    if !selectedAddresses.contains(address) {
                        selectedAddresses.append(address)
                    }
                } else {
                    selectedAddresses.removeAll { $0 == address }
                }
            }
        )
    }

    private func syncMonitoring() {
        if notificationsEnabled {
            monitor.enable()
        } else {
            monitor.disable()
        }
    }
}
