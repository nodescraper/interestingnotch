//
//  ShelfSettingsView.swift
//  InterestingNotch
//
//  Created by Richard Kunkli on 07/08/2024.
//

import Defaults
import SwiftUI

struct Shelf: View {
    
    @Default(.shelfTapToOpen) var shelfTapToOpen: Bool
    @Default(.quickShareProvider) var quickShareProvider
    @Default(.expandedDragDetection) var expandedDragDetection: Bool
    @Default(.interestingShelf) var interestingShelf: Bool
    @StateObject private var quickShareService = QuickShareService.shared

    private var selectedProvider: QuickShareProvider? {
        quickShareService.availableProviders.first(where: { $0.id == quickShareProvider })
    }
    
    var body: some View {
        Form {
            SettingsHeaderSection(info: SettingsPage.shelf.info, isOn: $interestingShelf)

            if interestingShelf {
                Section {
                    Defaults.Toggle(key: .openShelfByDefault) {
                        Text("Open the shelf when it has items")
                    }
                    Defaults.Toggle(key: .reverseShelfOrdering) {
                        Text("Show newest items first")
                    }
                    Defaults.Toggle(key: .expandedDragDetection) {
                        Text("Larger drop area")
                    }
                    .onChange(of: expandedDragDetection) {
                        NotificationCenter.default.post(
                            name: Notification.Name.expandedDragDetectionChanged,
                            object: nil
                        )
                    }
                } header: {
                    Text("Shelf")
                } footer: {
                    Text("The larger drop area lets you drop files near the notch, not only on it.")
                }

                Section {
                    Defaults.Toggle(key: .copyOnDrag) {
                        Text("Copy items instead of moving them")
                    }
                    Defaults.Toggle(key: .autoRemoveShelfItems) {
                        Text("Remove items after dragging them out")
                    }
                } header: {
                    Text("Dragging out")
                }

                Section {
                    Picker("Share with", selection: $quickShareProvider) {
                        ForEach(quickShareService.availableProviders, id: \.id) { provider in
                            Label {
                                Text(provider.id)
                            } icon: {
                                providerIcon(provider.id)
                            }
                            .tag(provider.id)
                        }
                    }
                    .pickerStyle(.menu)
                } header: {
                    Text("Quick Share")
                } footer: {
                    Text("Click the share button on the shelf to choose files, or drop files on it to share them right away.")
                }
            } else {
                SettingsOffNote(text: "Turn on Shelf to keep files in the notch.")
            }
        }
        .navigationTitle(SettingsPage.shelf.info.title)
    }

    @ViewBuilder
    private func providerIcon(_ id: String) -> some View {
        Group {
            if let icon = quickShareService.icon(for: id, size: 16) {
                Image(nsImage: icon)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: "square.and.arrow.up")
            }
        }
        .frame(width: 16, height: 16)
    }
}
