//
//  TabsSettingsView.swift
//  InterestingNotch
//
//  One list for every notch tab. Home always comes first; Shelf and widgets
//  are equal entries that can be reordered, removed and added.
//

import Defaults
import SwiftUI

struct TabsSettingsView: View {
    @ObservedObject private var engine = WidgetEngine.shared
    @ObservedObject private var coordinator = InterestingViewCoordinator.shared
    @Default(.pinnedWidgetIDs) private var pinnedWidgetIDs
    @Default(.interestingShelf) private var interestingShelf
    @Default(.tabOrder) private var tabOrder

    private var enabledTabs: [TabModel] {
        TabSelectionModelBuilder.secondaryTabs(
            interestingShelf: interestingShelf,
            pinnedWidgetIDs: pinnedWidgetIDs,
            availableWidgets: engine.widgets,
            tabOrder: tabOrder
        )
    }

    private var addableTabs: [TabModel] {
        var tabs: [TabModel] = []
        if !interestingShelf {
            tabs.append(TabModel(label: "Shelf", icon: "tray.fill", view: .shelf))
        }
        let sources = WidgetTabResolver.sources(from: engine.widgets)
        for source in sources where !pinnedWidgetIDs.contains(source.id) {
            tabs.append(TabModel(label: source.title, icon: source.icon, view: .widget(id: source.id)))
        }
        return tabs.sorted { $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending }
    }

    var body: some View {
        Form {
            SettingsHeaderSection(info: SettingsPage.tabs.info)

            Section {
                tabRow(TabModel(label: "Home", icon: "house.fill", view: .home)) {
                    Text("Always first")
                        .foregroundStyle(.secondary)
                }
                .moveDisabled(true)

                ForEach(enabledTabs) { tab in
                    tabRow(tab) {
                        HStack(spacing: 2) {
                            moveButton("chevron.up", help: "Move up") { move(tab, by: -1) }
                                .disabled(tab.id == enabledTabs.first?.id)
                            moveButton("chevron.down", help: "Move down") { move(tab, by: 1) }
                                .disabled(tab.id == enabledTabs.last?.id)
                        }
                        .padding(.trailing, 6)
                        Button {
                            remove(tab)
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .foregroundStyle(.red)
                        }
                        .buttonStyle(.borderless)
                        .help("Remove from the notch")
                    }
                    // Drag a row onto another to put it in that row's place.
                    .draggable(tab.id)
                    .dropDestination(for: String.self) { ids, _ in
                        guard let id = ids.first else { return false }
                        return moveTab(id: id, before: tab.id)
                    }
                    .contextMenu {
                        Button("Move Up") { move(tab, by: -1) }
                            .disabled(tab.id == enabledTabs.first?.id)
                        Button("Move Down") { move(tab, by: 1) }
                            .disabled(tab.id == enabledTabs.last?.id)
                        Divider()
                        Button("Remove from Notch", role: .destructive) { remove(tab) }
                    }
                }
            } header: {
                Text("In the notch")
            } footer: {
                Text("Use the arrows or drag a tab onto another to reorder.")
            }

            if !addableTabs.isEmpty {
                Section {
                    ForEach(addableTabs) { tab in
                        tabRow(tab) {
                            Button {
                                add(tab)
                            } label: {
                                Image(systemName: "plus.circle.fill")
                                    .foregroundStyle(.green)
                            }
                            .buttonStyle(.borderless)
                            .help("Add to the notch")
                        }
                    }
                } header: {
                    Text("More tabs")
                }
            }

            Section {
                Toggle("Always show the tab bar", isOn: $coordinator.alwaysShowTabs)
            } footer: {
                Text("When off, the tab bar only appears when you have widget tabs or files on the shelf.")
            }
        }
        .navigationTitle(SettingsPage.tabs.info.title)
    }

    private func info(for tab: TabModel) -> SettingsPageInfo {
        switch tab.view {
        case .shelf:
            return SettingsPage.shelf.info
        case .widget(let id):
            return WidgetSettingsCatalog.info(id: id, name: tab.label, fallbackSymbol: tab.icon)
        default:
            return SettingsPageInfo(title: tab.label, symbol: tab.icon, color: .gray, summary: "")
        }
    }

    private func tabRow<Trailing: View>(
        _ tab: TabModel,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        let info = info(for: tab)
        return HStack(spacing: 10) {
            SettingsIconTile(symbol: info.symbol, color: info.color, size: 24)
            Text(info.title)
            Spacer()
            trailing()
        }
    }

    // MARK: Actions

    private func moveButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help(help)
    }

    /// Puts the dragged tab where the target tab is (target moves down, or up
    /// when dragging downwards).
    private func moveTab(id: String, before targetID: String) -> Bool {
        var ids = enabledTabs.map(\.id)
        guard id != targetID,
              let from = ids.firstIndex(of: id),
              let to = ids.firstIndex(of: targetID)
        else { return false }
        ids.remove(at: from)
        ids.insert(id, at: to)
        withAnimation(.smooth) { tabOrder = ids }
        return true
    }

    private func move(_ tab: TabModel, by offset: Int) {
        var ids = enabledTabs.map(\.id)
        guard let index = ids.firstIndex(of: tab.id) else { return }
        let target = index + offset
        guard ids.indices.contains(target) else { return }
        ids.swapAt(index, target)
        withAnimation(.smooth) { tabOrder = ids }
    }

    private func remove(_ tab: TabModel) {
        switch tab.view {
        case .shelf:
            interestingShelf = false
        case .widget(let id):
            pinnedWidgetIDs = WidgetPinStore.unpin(id, in: pinnedWidgetIDs)
        default:
            break
        }
    }

    private func add(_ tab: TabModel) {
        switch tab.view {
        case .shelf:
            interestingShelf = true
        case .widget(let id):
            pinnedWidgetIDs = WidgetPinStore.pin(id, in: pinnedWidgetIDs)
        default:
            break
        }
        // New tabs go to the end of the saved order.
        if !tabOrder.isEmpty {
            tabOrder = tabOrder.filter { $0 != tab.id } + [tab.id]
        }
    }
}
