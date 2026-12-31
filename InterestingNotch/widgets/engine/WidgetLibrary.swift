//
//  WidgetLibrary.swift
//  InterestingNotch
//
//  Created by Codex on 2026-07-13.
//

import Foundation

enum WidgetLibrary {
    static var bundledManifests: [WidgetManifest] {
        [calendarManifest, colorPickerManifest, timerManifest, sportsManifest, clipboardHistoryManifest, voiceRecorderManifest, fileConverterManifest, systemMonitorManifest, openCodeLimitsManifest, openChamberStatusManifest, bambuddyManifest, homeAssistantManifest, githubManifest]
    }

    static func seedBundledManifestsIfNeeded(
        into directoryURL: URL,
        fileManager: FileManager = .default
    ) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]

        for manifest in bundledManifests {
            let fileURL = directoryURL.appendingPathComponent("\(manifest.id).notchwidget.json")
            guard !fileManager.fileExists(atPath: fileURL.path) else { continue }

            let data = try encoder.encode(manifest)
            try data.write(to: fileURL, options: .atomic)
        }
    }

    private static var colorPickerManifest: WidgetManifest {
        WidgetManifest(
            schema: 1,
            kind: .interactive,
            id: "color-picker",
            name: "Color Picker",
            author: "NodeScraper",
            source: nil,
            extract: nil,
            render: .init(
                template: .iconLabel,
                slots: [
                    "icon": .string("eyedropper.halffull"),
                    "label": .string("Pick colors"),
                    "color": .string("accent"),
                ]
            ),
            onTap: nil,
            permissions: ["screen-color-pick", "clipboard"],
            interactive: .init(type: .colorPicker)
        )
    }

    private static var calendarManifest: WidgetManifest {
        WidgetManifest(
            schema: 1,
            kind: .interactive,
            id: "calendar",
            name: "Calendar",
            author: "NodeScraper",
            source: nil,
            extract: nil,
            render: .init(
                template: .iconLabel,
                slots: [
                    "icon": .string("calendar"),
                    "label": .string("Full calendar"),
                    "color": .string("accent"),
                ]
            ),
            onTap: nil,
            permissions: ["calendar", "reminders"],
            interactive: .init(type: .calendar)
        )
    }

    private static var timerManifest: WidgetManifest {
        WidgetManifest(
            schema: 1,
            kind: .interactive,
            id: "timer",
            name: "Timer",
            author: "NodeScraper",
            source: nil,
            extract: nil,
            render: .init(
                template: .iconLabel,
                slots: [
                    "icon": .string("timer"),
                    "label": .string("Countdown timer"),
                    "color": .string("accent"),
                ]
            ),
            onTap: nil,
            permissions: nil,
            interactive: .init(type: .timer)
        )
    }

    private static var sportsManifest: WidgetManifest {
        WidgetManifest(
            schema: 1,
            kind: .interactive,
            id: "sports",
            name: "Sports",
            author: "NodeScraper",
            source: nil,
            extract: nil,
            render: .init(
                template: .iconLabel,
                slots: [
                    "icon": .string("sportscourt"),
                    "label": .string("Follow teams"),
                    "color": .string("accent"),
                ]
            ),
            onTap: nil,
            permissions: nil,
            interactive: .init(type: .sports)
        )
    }

    private static var clipboardHistoryManifest: WidgetManifest {
        WidgetManifest(
            schema: 1,
            kind: .interactive,
            id: "clipboard-history",
            name: "Clipboard History",
            author: "NodeScraper",
            source: nil,
            extract: nil,
            render: .init(
                template: .iconLabel,
                slots: [
                    "icon": .string("document.on.clipboard"),
                    "label": .string("Recent clips"),
                    "color": .string("accent"),
                ]
            ),
            onTap: nil,
            permissions: ["clipboard"],
            interactive: .init(type: .clipboardHistory)
        )
    }

    private static var voiceRecorderManifest: WidgetManifest {
        WidgetManifest(
            schema: 1,
            kind: .interactive,
            id: "voice-recorder",
            name: "Voice Recorder",
            author: "NodeScraper",
            source: nil,
            extract: nil,
            render: .init(
                template: .iconLabel,
                slots: [
                    "icon": .string("mic.fill"),
                    "label": .string("Record voice notes"),
                    "color": .string("accent"),
                ]
            ),
            onTap: nil,
            permissions: ["microphone"],
            interactive: .init(type: .voiceRecorder)
        )
    }

    private static var fileConverterManifest: WidgetManifest {
        WidgetManifest(
            schema: 1,
            kind: .interactive,
            id: "file-converter",
            name: "File Converter",
            author: "NodeScraper",
            source: nil,
            extract: nil,
            render: .init(
                template: .iconLabel,
                slots: [
                    "icon": .string("arrow.trianglehead.2.clockwise.rotate.90"),
                    "label": .string("Convert images & PDFs"),
                    "color": .string("accent"),
                ]
            ),
            onTap: nil,
            permissions: nil,
            interactive: .init(type: .fileConverter)
        )
    }
    
        private static var openCodeLimitsManifest: WidgetManifest {
            WidgetManifest(
                schema: 1,
                kind: .interactive,
                id: "opencode-go-usage",
                name: "OpenCode Go Usage",
                author: "NodeScraper",
                source: nil,
                extract: nil,
                render: .init(
                    template: .iconLabel,
                    slots: [
                        "icon": .string("chart.bar.fill"),
                        "label": .string("OpenCode Go limits"),
                        "color": .string("accent"),
                    ]
                ),
                onTap: nil,
                permissions: nil,
                interactive: .init(type: .openCodeLimits)
            )
        }

        private static var openChamberStatusManifest: WidgetManifest {
            WidgetManifest(
                schema: 1,
                kind: .interactive,
                id: "openchamber-status",
                name: "OpenChamber",
                author: "NodeScraper",
                source: nil,
                extract: nil,
                render: .init(
                    template: .iconLabel,
                    slots: [
                        "icon": .string("bubble.left.and.text.bubble.right.fill"),
                        "label": .string("Agent status"),
                        "color": .string("accent"),
                    ]
                ),
                onTap: nil,
                permissions: nil,
                interactive: .init(type: .openChamberStatus)
            )
        }

        private static var githubManifest: WidgetManifest {
            WidgetManifest(
                schema: 1,
                kind: .interactive,
                id: "github",
                name: "GitHub",
                author: "NodeScraper",
                source: nil,
                extract: nil,
                render: .init(
                    template: .iconLabel,
                    slots: [
                        "icon": .string("chevron.left.forwardslash.chevron.right"),
                        "label": .string("GitHub"),
                        "color": .string("accent"),
                    ]
                ),
                onTap: nil,
                permissions: nil,
                interactive: .init(type: .github)
            )
        }

        private static var homeAssistantManifest: WidgetManifest {
            WidgetManifest(
                schema: 1,
                kind: .interactive,
                id: "home-assistant",
                name: "Home Assistant",
                author: "NodeScraper",
                source: nil,
                extract: nil,
                render: .init(
                    template: .iconLabel,
                    slots: [
                        "icon": .string("house.fill"),
                        "label": .string("Smart home"),
                        "color": .string("accent"),
                    ]
                ),
                onTap: nil,
                permissions: nil,
                interactive: .init(type: .homeAssistant)
            )
        }

        private static var bambuddyManifest: WidgetManifest {
            WidgetManifest(
                schema: 1,
                kind: .interactive,
                id: "bambuddy",
                name: "Bambuddy",
                author: "NodeScraper",
                source: nil,
                extract: nil,
                render: .init(
                    template: .iconLabel,
                    slots: [
                        "icon": .string("cube.fill"),
                        "label": .string("3D printers"),
                        "color": .string("accent"),
                    ]
                ),
                onTap: nil,
                permissions: nil,
                interactive: .init(type: .bambuddy)
            )
        }

        private static var systemMonitorManifest: WidgetManifest {
        WidgetManifest(
            schema: 1,
            kind: .data,
            id: "system-monitor",
            name: "System Monitor",
            author: "NodeScraper",
            source: .init(
                type: .framework,
                run: nil,
                url: nil,
                method: nil,
                headers: nil,
                api: "system-monitor",
                interval: 3,
                timeout: nil,
                cwd: nil,
                env: nil
            ),
            extract: .init(
                method: .jsonPath,
                pattern: nil,
                path: "$",
                table: nil
            ),
            render: .init(
                template: .text,
                slots: [
                    "icon": .string("cpu"),
                    "label": .string("System Monitor"),
                    "color": .string("accent"),
                ]
            ),
            onTap: nil,
            permissions: nil,
            interactive: nil
        )
    }

}
