//
//  HomeAssistantSettingsView.swift
//  InterestingNotch
//
//  Home Assistant connection (address + long-lived access token) and the
//  device picker: which entities show on the tab (and in what order), and
//  which ones alert in the notch when their state changes.
//

import Defaults
import SwiftUI

struct HomeAssistantSettingsView: View {
    var headerInfo: SettingsPageInfo? = nil
    @ObservedObject private var engine = WidgetEngine.shared
    @Default(.homeAssistantURL) private var url
    @Default(.homeAssistantEntities) private var shown
    @Default(.homeAssistantAlertEntities) private var alerting

    @State private var draftURL = ""
    @State private var draftToken = ""
    @State private var hasSavedToken = HomeAssistantToken.read() != nil
    @State private var catalog: [HACatalogEntity] = []
    @State private var status: String?
    @State private var loading = false
    @State private var search = ""

    static let widgetID = "home-assistant"

    private var model: HomeAssistantWidgetModel? {
        engine.widgets.first(where: { $0.id == Self.widgetID })?.interactiveRuntime as? HomeAssistantWidgetModel
    }

    var body: some View {
        Form {
            if let headerInfo {
                SettingsHeaderSection(info: headerInfo)
            }

            Section {
                TextField("Address", text: $draftURL, prompt: Text("http://homeassistant.local:8123"))
                SecureField("Access token", text: $draftToken, prompt: Text(hasSavedToken ? "Saved – type to replace" : "Long-lived access token"))
                HStack {
                    if let status {
                        Text(status).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                    }
                    Spacer()
                    if loading { ProgressView().controlSize(.small) }
                    Button("Save & Connect", action: save)
                        .disabled(draftURL.trimmingCharacters(in: .whitespaces).isEmpty || (!hasSavedToken && draftToken.isEmpty))
                }
            } header: {
                Text("Server")
            } footer: {
                Text("Create a token in Home Assistant → your profile → Security → Long-lived access tokens. It's stored privately in the app's own folder.")
            }

            if !shown.isEmpty {
                Section {
                    ForEach(Array(shown.enumerated()), id: \.element) { index, id in
                        HStack {
                            entityLabel(catalog.first { $0.id == id } ?? HACatalogEntity(id: id, name: id, icon: "mdi:help-circle-outline", area: nil))
                            Spacer()
                            Button { move(id, by: -1) } label: { Image(systemName: "chevron.up") }
                                .buttonStyle(.borderless).disabled(index == 0)
                            Button { move(id, by: 1) } label: { Image(systemName: "chevron.down") }
                                .buttonStyle(.borderless).disabled(index == shown.count - 1)
                        }
                    }
                } header: {
                    Text("On the tab")
                }
            }

            Section {
                TextField("Search", text: $search, prompt: Text("Search devices"))
                if catalog.isEmpty {
                    Text(model?.isConnected == true ? "Loading devices…" : "Connect to choose devices.")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Devices")
            } footer: {
                Text("Tab: show it on the Home Assistant tab. Alert: show its changes in the notch (doorbell, door opened, washer done…).")
            }

            ForEach(groups, id: \.room) { group in
                Section(group.room) {
                    ForEach(group.entities) { entity in
                        HStack {
                            entityLabel(entity)
                            Spacer()
                            Toggle("Tab", isOn: binding(for: entity.id, in: $shown))
                                .toggleStyle(.button)
                            Toggle(isOn: binding(for: entity.id, in: $alerting)) {
                                Image(systemName: "bell.fill")
                            }
                            .toggleStyle(.button)
                            .help("Alert in the notch")
                        }
                    }
                }
            }
        }
        .navigationTitle(headerInfo?.title ?? "Home Assistant")
        .onAppear {
            draftURL = url
            Task { await loadCatalog() }
        }
        .onChange(of: shown) { _, _ in model?.reconnect() }
        .onChange(of: alerting) { _, _ in model?.reconnect() }
    }

    private var groups: [(room: String, entities: [HACatalogEntity])] {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        let filtered = query.isEmpty ? catalog : catalog.filter {
            $0.name.lowercased().contains(query) || $0.id.contains(query) || ($0.area?.lowercased().contains(query) ?? false)
        }
        var order: [String] = []
        var byRoom: [String: [HACatalogEntity]] = [:]
        for entity in filtered {
            let room = entity.area ?? "No room"
            if byRoom[room] == nil { order.append(room) }
            byRoom[room, default: []].append(entity)
        }
        return order.map { ($0, byRoom[$0] ?? []) }
    }

    private func entityLabel(_ entity: HACatalogEntity) -> some View {
        HStack(spacing: 8) {
            MDIIcon(name: entity.icon, size: 16)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 0) {
                Text(entity.name)
                Text(entity.id).font(.caption).foregroundStyle(.tertiary)
            }
        }
    }

    private func binding(for id: String, in list: Binding<[String]>) -> Binding<Bool> {
        Binding(
            get: { list.wrappedValue.contains(id) },
            set: { on in
                if on, !list.wrappedValue.contains(id) { list.wrappedValue.append(id) }
                if !on { list.wrappedValue.removeAll { $0 == id } }
            }
        )
    }

    private func move(_ id: String, by offset: Int) {
        guard let index = shown.firstIndex(of: id), shown.indices.contains(index + offset) else { return }
        shown.swapAt(index, index + offset)
    }

    private func save() {
        url = draftURL.trimmingCharacters(in: .whitespacesAndNewlines)
        var newToken: String?
        if !draftToken.isEmpty {
            newToken = draftToken
            hasSavedToken = HomeAssistantToken.save(draftToken)
            draftToken = ""
        }
        model?.reconnect(token: newToken)
        Task {
            // Give the connection a moment, then load the device list.
            try? await Task.sleep(for: .seconds(1.5))
            await loadCatalog()
        }
    }

    private func loadCatalog() async {
        guard let model else {
            status = "Add the Home Assistant widget as a tab first."
            return
        }
        loading = true
        defer { loading = false }
        for _ in 0..<10 where !model.isConnected {
            try? await Task.sleep(for: .seconds(0.5))
        }
        do {
            catalog = try await model.fetchCatalog()
            status = "Connected · \(catalog.count) devices"
        } catch {
            status = model.errorMessage ?? (error as? LocalizedError)?.errorDescription
        }
    }
}
