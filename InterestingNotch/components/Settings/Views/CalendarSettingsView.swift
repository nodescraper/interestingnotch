//
//  CalendarSettingsView.swift
//  InterestingNotch
//
//  Created by Richard Kunkli on 07/08/2024.
//

import Defaults
import EventKit
import SwiftUI

struct CalendarSettings: View {
    @ObservedObject private var calendarManager = CalendarManager.shared
    @Default(.showCalendar) var showCalendar: Bool
    @Default(.hideCompletedReminders) var hideCompletedReminders
    @Default(.hideAllDayEvents) var hideAllDayEvents
    @Default(.autoScrollToNextEvent) var autoScrollToNextEvent

    var body: some View {
        Form {
            SettingsHeaderSection(info: SettingsPage.calendar.info, isOn: $showCalendar)

            if showCalendar {
                Section {
                    Defaults.Toggle(key: .autoScrollToNextEvent) {
                        Text("Scroll to the next event")
                    }
                    Defaults.Toggle(key: .showFullEventTitles) {
                        Text("Show full event titles")
                    }
                    Defaults.Toggle(key: .hideAllDayEvents) {
                        Text("Hide all-day events")
                    }
                    Defaults.Toggle(key: .hideCompletedReminders) {
                        Text("Hide completed reminders")
                    }
                } header: {
                    Text("Display")
                }

                Section {
                    if calendarManager.calendarAuthorizationStatus != .fullAccess {
                        accessRow(
                            text: "InterestingNotch can't read your calendars.",
                            button: "Allow access…"
                        ) {
                            let granted = await SystemPermissionManager.shared.requestCalendarAccess()
                            if !granted {
                                SystemPermissionManager.shared.openSettings(.calendars)
                            }
                            await calendarManager.checkCalendarAuthorization()
                        }
                    } else {
                        ForEach(calendarManager.eventCalendars, id: \.id) { calendar in
                            selectionToggle(for: calendar)
                        }
                    }
                } header: {
                    Text("Calendars")
                }

                Section {
                    if calendarManager.reminderAuthorizationStatus != .fullAccess {
                        accessRow(
                            text: "InterestingNotch can't read your reminders.",
                            button: "Allow access…"
                        ) {
                            let granted = await SystemPermissionManager.shared.requestRemindersAccess()
                            if !granted {
                                SystemPermissionManager.shared.openSettings(.reminders)
                            }
                            await calendarManager.checkReminderAuthorization()
                        }
                    } else {
                        ForEach(calendarManager.reminderLists, id: \.id) { list in
                            selectionToggle(for: list)
                        }
                    }
                } header: {
                    Text("Reminder lists")
                }
            } else {
                SettingsOffNote(text: "Turn on Calendar to show events and reminders on the Home tab.")
            }
        }
        .navigationTitle(SettingsPage.calendar.info.title)
        .onAppear {
            Task {
                await calendarManager.checkCalendarAuthorization()
                await calendarManager.checkReminderAuthorization()
            }
        }
    }

    private func selectionToggle(for calendar: CalendarModel) -> some View {
        Toggle(
            isOn: Binding(
                get: { calendarManager.getCalendarSelected(calendar) },
                set: { isSelected in
                    Task {
                        await calendarManager.setCalendarSelected(calendar, isSelected: isSelected)
                    }
                }
            )
        ) {
            Label {
                Text(calendar.title)
            } icon: {
                Circle()
                    .fill(Color(nsColor: calendar.color))
                    .frame(width: 10, height: 10)
            }
        }
    }

    private func accessRow(text: String, button: String, action: @escaping () async -> Void) -> some View {
        HStack {
            Label(text, systemImage: "lock.fill")
                .foregroundStyle(.secondary)
            Spacer()
            Button(button) {
                Task { await action() }
            }
        }
    }
}

func lighterColor(from nsColor: NSColor, amount: CGFloat = 0.14) -> Color {
    let srgb = nsColor.usingColorSpace(.sRGB) ?? nsColor
    var (r, g, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0,0,0,0)
    srgb.getRed(&r, green: &g, blue: &b, alpha: &a)

    func lighten(_ c: CGFloat) -> CGFloat {
        let increased = c + (1.0 - c) * amount
        return min(max(increased, 0), 1)
    }

    let nr = lighten(r)
    let ng = lighten(g)
    let nb = lighten(b)

    return Color(red: Double(nr), green: Double(ng), blue: Double(nb), opacity: Double(a))
}
