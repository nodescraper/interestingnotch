//
//  SettingsView.swift
//  InterestingNotch
//
//  Created by Richard Kunkli on 07/08/2024.
//  One window for settings and widgets, laid out like macOS System Settings:
//  searchable sidebar with grouped, color-coded pages. Every page's name,
//  icon, color, summary and search keywords are defined once in
//  `SettingsPage.info` so the sidebar and page headers always match.
//

import Defaults
import Sparkle
import SwiftUI

enum SettingsPage: Hashable {
    case general
    case appearance
    case displays
    case shortcuts
    case media
    case calendar
    case tabs
    case shelf
    case widget(String)
    case customWidgets
    case mirror
    case caffeine
    case weather
    case osd
    case battery
    case bluetooth
    case advanced
    case about
}

extension SettingsPage {
    /// Fixed pages. Widget pages come from `WidgetSettingsCatalog`.
    var info: SettingsPageInfo {
        switch self {
        case .general:
            SettingsPageInfo(
                title: "General", symbol: "gearshape.fill", color: .gray,
                summary: "Startup, language and how the notch opens and closes.",
                keywords: "launch login menu bar icon language hover delay haptics animation speed gestures swipe remember last tab pin button settings button quit")
        case .appearance:
            SettingsPageInfo(
                title: "Appearance", symbol: "paintbrush.fill", color: .blue,
                summary: "Liquid Glass, accent color and the look of the notch.",
                keywords: "liquid glass accent color color shadow corner radius face animation idle")
        case .displays:
            SettingsPageInfo(
                title: "Displays", symbol: "display", color: .blue,
                summary: "Which screens show the notch and how tall it is.",
                keywords: "monitor screen external all displays preferred switch notch height size menu bar")
        case .shortcuts:
            SettingsPageInfo(
                title: "Keyboard Shortcuts", symbol: "command", color: .gray,
                summary: "Open the notch or show a sneak peek from the keyboard.",
                keywords: "hotkey keyboard sneak peek toggle")
        case .media:
            SettingsPageInfo(
                title: "Media", symbol: "play.fill", color: .pink,
                summary: "The music player on the Home tab and its live activity.",
                keywords: "music player now playing spotify apple music youtube source sneak peek live activity full screen lyrics controls spectrogram waveform tint album art blur slider")
        case .calendar:
            SettingsPageInfo(
                title: "Calendar", symbol: "calendar", color: .red,
                summary: "Upcoming events and reminders on the Home tab.",
                keywords: "events reminders all-day calendars schedule")
        case .tabs:
            SettingsPageInfo(
                title: "Tabs", symbol: "rectangle.split.3x1.fill", color: .purple,
                summary: "Choose and order the tabs in the notch.",
                keywords: "order reorder add remove widgets library tab bar pin")
        case .shelf:
            SettingsPageInfo(
                title: "Shelf", symbol: "tray.fill", color: .orange,
                summary: "Drop files on the notch to keep them close at hand.",
                keywords: "files drag drop airdrop quick share copy")
        case .widget:
            SettingsPageInfo(title: "Widget", symbol: "square.grid.2x2.fill", color: .gray, summary: "")
        case .customWidgets:
            SettingsPageInfo(
                title: "Custom Widgets", symbol: "curlybraces", color: .pink,
                summary: "Show your own sneak peeks from JSON files.",
                keywords: "json script peek beta folder")
        case .mirror:
            SettingsPageInfo(
                title: "Mirror", symbol: "camera.fill", color: .teal,
                summary: "A quick camera preview from the notch header.",
                keywords: "webcam camera preview")
        case .caffeine:
            SettingsPageInfo(
                title: "Caffeine", symbol: "cup.and.saucer.fill", color: .brown,
                summary: "Keep your Mac awake from the notch header.",
                keywords: "awake sleep display amphetamine")
        case .weather:
            SettingsPageInfo(
                title: "Weather", symbol: "cloud.sun.fill", color: .cyan,
                summary: "Temperature and conditions in the notch header.",
                keywords: "temperature rain sun forecast")
        case .osd:
            SettingsPageInfo(
                title: "Volume & Brightness", symbol: "speaker.wave.2.fill", color: .indigo,
                summary: "Show volume, brightness and keyboard light changes in the notch.",
                keywords: "osd hud volume brightness keyboard backlight betterdisplay lunar option key")
        case .battery:
            SettingsPageInfo(
                title: "Battery", symbol: "battery.100percent.bolt", color: .green,
                summary: "Battery status in the notch header and charging alerts.",
                keywords: "charging power percentage plugged low power")
        case .bluetooth:
            SettingsPageInfo(
                title: "Bluetooth", symbol: "dot.radiowaves.left.and.right", color: .blue,
                summary: "Alerts when headphones and other devices connect.",
                keywords: "airpods headphones devices connect disconnect")
        case .advanced:
            SettingsPageInfo(
                title: "Advanced", symbol: "gearshape.2.fill", color: .gray,
                summary: "Gestures, lock screen and screen recording.",
                keywords: "hover area title bar lock screen screen recording mission control gesture direction")
        case .about:
            SettingsPageInfo(
                title: "About", symbol: "info.circle.fill", color: .gray,
                summary: "Version, updates and source code.",
                keywords: "version update sparkle github")
        }
    }
}

/// Icon, color and summary for each built-in widget's settings page and tab row.
enum WidgetSettingsCatalog {
    static func info(id: String, name: String, fallbackSymbol: String) -> SettingsPageInfo {
        switch id {
        case "clipboard-history":
            SettingsPageInfo(title: name, symbol: "doc.on.clipboard.fill", color: .blue,
                             summary: "Recent text, links and images you copied.",
                             keywords: "copy paste history")
        case "color-picker":
            SettingsPageInfo(title: name, symbol: "eyedropper.halffull", color: .pink,
                             summary: "Pick colors anywhere on screen and copy their values.",
                             keywords: "color color eyedropper hex")
        case "file-converter":
            SettingsPageInfo(title: name, symbol: "arrow.triangle.2.circlepath", color: .green,
                             summary: "Drop a file to convert it to another format.",
                             keywords: "convert image video audio format")
        case "system-monitor":
            SettingsPageInfo(title: name, symbol: "cpu.fill", color: .gray,
                             summary: "CPU, memory, disk and network at a glance.",
                             keywords: "cpu ram memory disk network usage")
        case "sports":
            SettingsPageInfo(title: name, symbol: "sportscourt.fill", color: .green,
                             summary: "Live scores and fixtures for the teams you follow.",
                             keywords: "football soccer scores teams leagues live")
        case "timer":
            SettingsPageInfo(title: name, symbol: "timer", color: .orange,
                             summary: "A countdown timer in the notch.",
                             keywords: "countdown alarm")
        case "voice-recorder":
            SettingsPageInfo(title: name, symbol: "mic.fill", color: .red,
                             summary: "Record quick voice notes.",
                             keywords: "audio memo record")
        case "calendar":
            SettingsPageInfo(title: name, symbol: "calendar", color: .red,
                             summary: "Your full calendar as its own tab.",
                             keywords: "events schedule")
        case OpenCodeLimitsSettingsView.widgetID:
            SettingsPageInfo(title: name, symbol: "chart.bar.fill", color: .indigo,
                             summary: "Your OpenCode Go usage limits.",
                             keywords: "opencode usage limits quota")
        case OpenChamberStatusSettingsView.widgetID:
            SettingsPageInfo(title: name, symbol: "bubble.left.and.text.bubble.right.fill", color: .purple,
                             summary: "What your OpenChamber agents are doing right now.",
                             keywords: "agent status opencode")
        case GitHubSettingsView.widgetID:
            SettingsPageInfo(title: name, symbol: "chevron.left.forwardslash.chevron.right", color: .gray,
                             summary: "Pull requests, reviews, CI and your GitHub inbox.",
                             keywords: "git pull request ci actions dependabot issues")
        case HomeAssistantSettingsView.widgetID:
            SettingsPageInfo(title: name, symbol: "house.fill", color: .cyan,
                             summary: "Lights, switches and sensors from Home Assistant.",
                             keywords: "smart home lights hass sensors")
        case BambuddySettingsView.widgetID:
            SettingsPageInfo(title: name, symbol: "cube.fill", color: .green,
                             summary: "Your Bambu Lab printers via Bambuddy.",
                             keywords: "3d printer bambu print")
        default:
            SettingsPageInfo(title: name, symbol: fallbackSymbol, color: .gray,
                             summary: "A widget in the notch.")
        }
    }
}

/// Which page the settings window shows; lets other code open a specific page.
@MainActor
final class SettingsNavigation: ObservableObject {
    static let shared = SettingsNavigation()
    @Published var page: SettingsPage = .general
}

private struct SettingsRow: Identifiable {
    let page: SettingsPage
    let info: SettingsPageInfo
    var id: SettingsPage { page }
}

private struct SettingsGroup: Identifiable {
    let title: String?
    let rows: [SettingsRow]
    var id: String { title ?? rows.first?.info.title ?? "" }
}

struct SettingsView: View {
    @ObservedObject private var navigation = SettingsNavigation.shared
    @ObservedObject private var engine = WidgetEngine.shared
    @Default(.pinnedWidgetIDs) private var pinnedWidgetIDs
    @Default(.interestingShelf) private var interestingShelf
    @Default(.tabOrder) private var tabOrder
    @State private var searchText = ""
    @State private var accentColorUpdateTrigger = UUID()
    @State private var widgetsLoaded = false

    let updaterController: SPUStandardUpdaterController?

    init(updaterController: SPUStandardUpdaterController? = nil) {
        self.updaterController = updaterController
    }

    // MARK: Sidebar model

    private func rows(_ pages: [SettingsPage]) -> [SettingsRow] {
        pages.map { SettingsRow(page: $0, info: $0.info) }
    }

    private var groups: [SettingsGroup] {
        [
            SettingsGroup(title: nil, rows: rows([.general, .appearance, .displays, .shortcuts])),
            SettingsGroup(title: "Home", rows: rows([.media, .calendar])),
            SettingsGroup(title: "Tabs & Widgets", rows: tabsAndWidgetRows),
            SettingsGroup(title: "Header Buttons", rows: rows([.mirror, .caffeine, .weather])),
            SettingsGroup(title: "Alerts", rows: rows([.osd, .battery, .bluetooth])),
            SettingsGroup(title: nil, rows: rows([.advanced, .about])),
        ]
    }

    /// Tabs page, one page per enabled tab in notch order, then custom widgets.
    private var tabsAndWidgetRows: [SettingsRow] {
        var result = rows([.tabs])

        let tabs = TabSelectionModelBuilder.secondaryTabs(
            interestingShelf: interestingShelf,
            pinnedWidgetIDs: pinnedWidgetIDs,
            availableWidgets: engine.widgets,
            tabOrder: tabOrder
        )
        for tab in tabs {
            switch tab.view {
            case .shelf:
                result.append(SettingsRow(page: .shelf, info: SettingsPage.shelf.info))
            case .widget(let id):
                result.append(SettingsRow(
                    page: .widget(id),
                    info: WidgetSettingsCatalog.info(id: id, name: tab.label, fallbackSymbol: tab.icon)
                ))
            default:
                break
            }
        }

        result += rows([.customWidgets])
        return result
    }

    private var filteredGroups: [SettingsGroup] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return groups.compactMap { group in
            let rows = group.rows.filter { $0.info.matches(query) }
            return rows.isEmpty ? nil : SettingsGroup(title: group.title, rows: rows)
        }
    }

    // MARK: Body

    var body: some View {
        NavigationSplitView {
            List(selection: $navigation.page) {
                ForEach(filteredGroups) { group in
                    if let title = group.title {
                        Section(title) { sidebarRows(group.rows) }
                    } else {
                        Section { sidebarRows(group.rows) }
                    }
                }
            }
            .listStyle(.sidebar)
            // Solid sidebar instead of the translucent default.
            .scrollContentBackground(.hidden)
            .background(Color(nsColor: .windowBackgroundColor))
            .searchable(text: $searchText, placement: .sidebar, prompt: "Search")
            .toolbar(removing: .sidebarToggle)
            .navigationSplitViewColumnWidth(min: 210, ideal: 230, max: 270)
        } detail: {
            detail(for: navigation.page)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // On every page, so all pages get the same toolbar height and
                // title padding (pages without a toolbar item got a shorter one).
                .toolbar {
                    Button("Quit InterestingNotch") {
                        NSApp.terminate(nil)
                    }
                }
        }
        .navigationSplitViewStyle(.balanced)
        .formStyle(.grouped)
        .frame(minWidth: 780, minHeight: 560)
        .tint(.effectiveAccent)
        .id(accentColorUpdateTrigger)
        .task {
            guard !widgetsLoaded else { return }
            widgetsLoaded = true
            WidgetLaunchLoader().loadWidgets()
        }
        .onChange(of: pinnedWidgetIDs) { _, ids in
            // Leave a widget page whose widget was just removed.
            if case .widget(let id) = navigation.page, !ids.contains(id) {
                navigation.page = .tabs
            }
        }
        .onChange(of: interestingShelf) { _, enabled in
            if !enabled && navigation.page == .shelf {
                navigation.page = .tabs
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .accentColorChanged)) { _ in
            accentColorUpdateTrigger = UUID()
        }
    }

    private func sidebarRows(_ rows: [SettingsRow]) -> some View {
        ForEach(rows) { row in
            Label {
                Text(row.info.title)
            } icon: {
                SettingsIconTile(symbol: row.info.symbol, color: row.info.color)
            }
            .tag(row.page)
        }
    }

    @ViewBuilder
    private func detail(for page: SettingsPage) -> some View {
        switch page {
        case .general: GeneralSettings()
        case .appearance: Appearance()
        case .displays: DisplaySettings()
        case .shortcuts: Shortcuts()
        case .media: Media()
        case .calendar: CalendarSettings()
        case .tabs: TabsSettingsView()
        case .shelf: Shelf()
        case .widget(let id): WidgetSettingsPage(widgetID: id)
        case .customWidgets: CustomWidgetsSettingsView()
        case .mirror: MirrorSettings()
        case .caffeine: CaffeineSettings()
        case .weather: WeatherSettings()
        case .osd: OSDSettings()
        case .battery: Charge()
        case .bluetooth: BluetoothDevicesSettingsView()
        case .advanced: Advanced()
        case .about:
            About(
                updaterController: updaterController
                    ?? SPUStandardUpdaterController(
                        startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil)
            )
        }
    }
}

/// Settings page for one widget tab.
private struct WidgetSettingsPage: View {
    @ObservedObject private var engine = WidgetEngine.shared

    let widgetID: String

    private var widget: Widget? {
        engine.widgets.first(where: { $0.id == widgetID })
    }

    var body: some View {
        if let widget {
            let source = WidgetTabResolver.sources(from: [widget]).first
            let info = WidgetSettingsCatalog.info(
                id: widget.id,
                name: widget.manifest.name,
                fallbackSymbol: source?.icon ?? "square.grid.2x2.fill"
            )
            switch widgetID {
            case "sports":
                SportsSettingsView(headerInfo: info)
            case OpenCodeLimitsSettingsView.widgetID:
                OpenCodeLimitsSettingsView(headerInfo: info)
            case OpenChamberStatusSettingsView.widgetID:
                OpenChamberStatusSettingsView(headerInfo: info)
            case BambuddySettingsView.widgetID:
                BambuddySettingsView(headerInfo: info)
            case HomeAssistantSettingsView.widgetID:
                HomeAssistantSettingsView(headerInfo: info)
            case GitHubSettingsView.widgetID:
                GitHubSettingsView(headerInfo: info)
            default:
                Form {
                    SettingsHeaderSection(info: info)
                    WorkshopInstalledSettingsRegistry.settingsSection(for: widget)
                }
                .navigationTitle(info.title)
            }
        } else {
            ContentUnavailableView(
                "Widget unavailable",
                systemImage: "exclamationmark.triangle",
                description: Text("This widget is no longer installed.")
            )
        }
    }
}

#Preview {
    SettingsView()
}
