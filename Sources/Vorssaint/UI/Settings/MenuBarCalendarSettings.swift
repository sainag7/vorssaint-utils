// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// The menu bar countdown's section on the Quick Tools page. The calendar
/// list is the island's own: one choice of calendars covers both places.
struct MenuBarCalendarSettingsSection: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var permissions = Permissions.shared
    @AppStorage(DefaultsKey.menuBarCalendarEnabled) private var enabled = false
    @AppStorage(DefaultsKey.menuBarCalendarStyle) private var style = MenuBarCalendarStyle.titleAndTime.rawValue
    @AppStorage(DefaultsKey.menuBarCalendarTitleLength) private var titleLength = MenuBarCalendarSupport.defaultTitleLength
    @AppStorage(DefaultsKey.menuBarCalendarLead) private var lead = MenuBarCalendarSupport.defaultLeadMinutes

    var body: some View {
        let text = MenuBarCalendarStrings.localized(l10n.language)
        let calendar = FeatureStrings.notchCalendar(l10n.language)
        Section {
            Toggle(text.toggle, isOn: $enabled)
                .onChange(of: enabled) { _, isOn in
                    if isOn, permissions.calendarAccess == .notDetermined { permissions.requestCalendar() }
                    MenuBarCalendarItem.shared.syncWithPreferences()
                }
            Text(text.toggleHint)
                .font(.caption)
                .foregroundStyle(.secondary)
            if enabled {
                if permissions.calendarAccess != .fullAccess {
                    Text(calendar.permission).font(.callout).foregroundStyle(.secondary)
                    HStack {
                        Button(calendar.allow, action: permissions.requestCalendar)
                            .disabled(permissions.requestingCalendar)
                        Button(calendar.settings, action: permissions.openCalendarSettings)
                    }
                    if permissions.calendarRequestFailed {
                        Text(calendar.requestFailed).font(.caption).foregroundStyle(.orange)
                    }
                }
                Picker(text.style, selection: $style) {
                    Text(text.styleTitleAndTime).tag(MenuBarCalendarStyle.titleAndTime.rawValue)
                    Text(text.styleTimeOnly).tag(MenuBarCalendarStyle.timeOnly.rawValue)
                }
                // A stored value outside the presets, from a backup, stays selectable.
                if MenuBarCalendarStyle.sanitized(style) == .titleAndTime {
                    let length = MenuBarCalendarSupport.titleLength(titleLength)
                    Picker(text.titleLength, selection: Binding(get: { length }, set: { titleLength = $0 })) {
                        ForEach(Set(MenuBarCalendarSupport.titleLengthPresets + [length]).sorted(), id: \.self) {
                            Text(String(format: text.characters, $0)).tag($0)
                        }
                    }
                }
                let minutes = MenuBarCalendarSupport.leadMinutes(lead)
                Picker(text.lead, selection: Binding(get: { minutes }, set: { lead = $0 })) {
                    ForEach(Set(MenuBarCalendarSupport.leadPresets + [minutes]).sorted(), id: \.self) {
                        Text($0 == MenuBarCalendarSupport.alwaysLead ? text.always
                             : AgentFormat.duration(TimeInterval($0 * 60), locale: l10n.language.formattingLocale(),
                                                    style: .short)).tag($0)
                    }
                }
                if permissions.calendarAccess == .fullAccess { NotchCalendarSelection() }
            }
        } header: {
            Text(text.title)
        }
        .settingsFormSectionAnchor(.menuBarCalendar)
    }
}
