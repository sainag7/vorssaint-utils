// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// What the menu bar countdown says at one moment. The item draws this and
/// nothing else, so every rule about which event wins lives in the support
/// functions below, where tests reach it without AppKit.
struct MenuBarCalendarLabel: Equatable {
    enum Kind: Equatable {
        /// Counting down to `event`'s start.
        case upcoming
        /// `event` began less than a minute ago.
        case starting
        /// Counting down to `event`'s end.
        case ongoing
    }

    let event: NotchCalendarEvent
    let kind: Kind
    /// Whole minutes to the moment counted to, rounded up, so "1m" stays on
    /// screen until the moment itself. Zero for `.starting`.
    let minutes: Int
    /// The event that starts right after `event` ends, named beside it during
    /// its last minutes.
    var then: NotchCalendarEvent? = nil
    /// Other events under way at the same time.
    var alsoOngoing = 0

    var target: Date {
        switch kind {
        case .upcoming: return event.start
        case .starting, .ongoing: return event.end
        }
    }
}

/// How much of the label to show.
enum MenuBarCalendarStyle: String, CaseIterable {
    case titleAndTime, timeOnly

    static func sanitized(_ raw: String?) -> MenuBarCalendarStyle {
        raw.flatMap(MenuBarCalendarStyle.init(rawValue:)) ?? .titleAndTime
    }
}

/// A video call found in an event, with the service's name when it is known.
struct MenuBarCalendarMeeting: Equatable, Sendable {
    let url: URL
    /// "Zoom", "Google Meet" and the like; nil for a link that only looks like a call.
    let service: String?
}

enum MenuBarCalendarSupport {
    // MARK: Preferences

    /// Stored for "Always": the next event shows however far off it is,
    /// within the today-and-tomorrow the item reads.
    static let alwaysLead = 0
    static let defaultLeadMinutes = alwaysLead
    static let leadPresets = [alwaysLead, 15, 30, 60, 120, 240]
    static let leadRange = 5...720

    static let defaultTitleLength = 16
    static let titleLengthPresets = [12, 16, 20, 24, 32, 48]
    static let titleLengthRange = 6...80

    /// While an event has this long left and the next starts within the same
    /// span after it, the label names both.
    static let backToBackWindow: TimeInterval = 10 * 60
    /// An event inside a longer one takes the label this long before it starts.
    static let interruptWindow: TimeInterval = 5 * 60
    /// How long a start reads "now".
    static let startingWindow: TimeInterval = 60

    static func isEnabled(in defaults: UserDefaults = .standard) -> Bool {
        AppFeature.menuBarCalendar.isAvailable(in: defaults)
            && defaults.bool(forKey: DefaultsKey.menuBarCalendarEnabled)
    }

    static func leadMinutes(_ minutes: Int) -> Int {
        minutes == alwaysLead ? alwaysLead : min(leadRange.upperBound, max(leadRange.lowerBound, minutes))
    }

    /// Infinite for "Always".
    static func leadTime(in defaults: UserDefaults = .standard) -> TimeInterval {
        let minutes = leadMinutes((defaults.object(forKey: DefaultsKey.menuBarCalendarLead) as? Int) ?? defaultLeadMinutes)
        return minutes == alwaysLead ? .infinity : TimeInterval(minutes * 60)
    }

    static func titleLength(_ characters: Int) -> Int {
        min(titleLengthRange.upperBound, max(titleLengthRange.lowerBound, characters))
    }

    static func titleLength(in defaults: UserDefaults = .standard) -> Int {
        titleLength((defaults.object(forKey: DefaultsKey.menuBarCalendarTitleLength) as? Int) ?? defaultTitleLength)
    }

    static func style(in defaults: UserDefaults = .standard) -> MenuBarCalendarStyle {
        .sanitized(defaults.string(forKey: DefaultsKey.menuBarCalendarStyle))
    }

    // MARK: Skipped events

    /// Events left out from their menu, by countdown key, each with the end it
    /// had when last read. Only identifiers are kept, and each is forgotten
    /// once its event is over.
    static func skipped(in defaults: UserDefaults = .standard) -> [String: Date] {
        (defaults.dictionary(forKey: DefaultsKey.menuBarCalendarSkipped) ?? [:]).compactMapValues { $0 as? Date }
    }

    static func skip(_ event: NotchCalendarEvent, in defaults: UserDefaults = .standard) {
        guard !event.countdownKey.isEmpty else { return }
        var skipped = skipped(in: defaults)
        skipped[event.countdownKey] = event.end
        storeSkipped(skipped, in: defaults)
    }

    static func storeSkipped(_ skipped: [String: Date], in defaults: UserDefaults = .standard) {
        if skipped.isEmpty { defaults.removeObject(forKey: DefaultsKey.menuBarCalendarSkipped) }
        else { defaults.set(skipped, forKey: DefaultsKey.menuBarCalendarSkipped) }
    }

    // MARK: Choosing what to show

    /// The label for `now`, or nil when nothing is under way or due within
    /// `leadTime` (infinite for "Always"), which hides the item. All-day and skipped events never
    /// count. An event under way shows its time left for its whole length.
    static func label(_ events: [NotchCalendarEvent], now: Date, leadTime: TimeInterval,
                      skipped: Set<String> = []) -> MenuBarCalendarLabel? {
        let timed = NotchCalendarSupport.ordered(events).filter {
            !$0.allDay && !NotchCalendarSupport.isChosen($0, in: skipped)
        }
        let ongoing = timed.filter { $0.start <= now && now < $0.end }
            .sorted { $0.end != $1.end ? $0.end < $1.end : $0.start > $1.start }
        let next = timed.first { $0.start > now && $0.start.timeIntervalSince(now) <= leadTime }

        guard let current = ongoing.first else {
            return next.map { MenuBarCalendarLabel(event: $0, kind: .upcoming, minutes: minutes(until: $0.start, now: now)) }
        }
        if let next {
            let left = current.end.timeIntervalSince(now)
            let gap = next.start.timeIntervalSince(current.end)
            if left <= backToBackWindow, gap >= 0, gap <= backToBackWindow {
                return MenuBarCalendarLabel(event: current, kind: .ongoing,
                                            minutes: minutes(until: current.end, now: now), then: next)
            }
            if next.start.timeIntervalSince(now) <= interruptWindow {
                return MenuBarCalendarLabel(event: next, kind: .upcoming, minutes: minutes(until: next.start, now: now))
            }
        }
        if now.timeIntervalSince(current.start) < startingWindow {
            return MenuBarCalendarLabel(event: current, kind: .starting, minutes: 0,
                                        alsoOngoing: ongoing.count - 1)
        }
        return MenuBarCalendarLabel(event: current, kind: .ongoing,
                                    minutes: minutes(until: current.end, now: now),
                                    alsoOngoing: ongoing.count - 1)
    }

    /// Whole minutes left, rounded up: 61 seconds is "2m", 60 is "1m".
    static func minutes(until target: Date, now: Date) -> Int {
        let seconds = target.timeIntervalSince(now)
        guard seconds.isFinite, seconds > 0 else { return 0 }
        return Int((seconds / 60).rounded(.up))
    }

    /// When the label must be worked out again: the next minute its time
    /// text rolls over, or the next moment an event enters or leaves it,
    /// whichever comes first. Always later than `now`.
    static func nextUpdate(_ events: [NotchCalendarEvent], now: Date, leadTime: TimeInterval,
                           label: MenuBarCalendarLabel?) -> Date {
        var candidates: [Date] = []
        if let label {
            let remaining = label.target.timeIntervalSince(now)
            if remaining > 0 {
                let step = remaining.truncatingRemainder(dividingBy: 60)
                candidates.append(now.addingTimeInterval(step > 0 ? step : 60))
            }
        }
        for event in events where !event.allDay {
            candidates += [event.start.addingTimeInterval(-leadTime),
                           event.start.addingTimeInterval(-interruptWindow),
                           event.start, event.start.addingTimeInterval(startingWindow),
                           event.end.addingTimeInterval(-backToBackWindow), event.end]
        }
        // A day change or a missed wake is caught by the next read anyway;
        // this bound only keeps one bad date from parking the timer forever.
        let fallback = now.addingTimeInterval(15 * 60)
        return candidates.filter { $0 > now && $0.timeIntervalSinceReferenceDate.isFinite }.min()
            .map { min($0, fallback) } ?? fallback
    }

    // MARK: Text

    /// A title held to `limit` characters, cut with an ellipsis.
    static func truncated(_ title: String, limit: Int) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let limit = max(2, limit)
        guard trimmed.count > limit else { return trimmed }
        return String(trimmed.prefix(limit - 1)).trimmingCharacters(in: .whitespaces) + "…"
    }

    static func displayTitle(_ event: NotchCalendarEvent, untitled: String) -> String {
        let title = event.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? untitled : title
    }

    /// "26m", "1h 5m", "2h", in the app's language.
    static func durationText(minutes: Int, locale: Locale) -> String {
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .abbreviated
        formatter.allowedUnits = [.hour, .minute]
        formatter.maximumUnitCount = 2
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        formatter.calendar = calendar
        return formatter.string(from: TimeInterval(max(0, minutes) * 60)) ?? "\(max(0, minutes))m"
    }

    /// How far off a start is, short: minutes in the last hour ("14m"),
    /// then whole hours rounded to the nearest ("4h"), then days and hours
    /// ("1d 3h"). A start hours away needs no minute precision.
    static func compactDurationText(minutes: Int, locale: Locale) -> String {
        guard minutes >= 60 else { return durationText(minutes: minutes, locale: locale) }
        let hours = max(1, Int((Double(minutes) / 60).rounded()))
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .abbreviated
        formatter.allowedUnits = [.day, .hour]
        formatter.maximumUnitCount = 2
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        formatter.calendar = calendar
        return formatter.string(from: TimeInterval(hours * 3600)) ?? "\(hours)h"
    }

    /// "in 14m", "in 4h", "26m left" or "now".
    static func timeText(_ label: MenuBarCalendarLabel, text: MenuBarCalendarStrings, locale: Locale) -> String {
        switch label.kind {
        case .starting: return text.now
        case .upcoming: return String(format: text.startsIn, compactDurationText(minutes: label.minutes, locale: locale))
        case .ongoing: return String(format: text.timeLeft, durationText(minutes: label.minutes, locale: locale))
        }
    }

    /// The whole menu bar title: "IDST In Class Review · 26m left",
    /// "IDST Review · 4m left → COMP 211", or "26m left" in the time-only style.
    static func title(_ label: MenuBarCalendarLabel, style: MenuBarCalendarStyle, titleLength: Int,
                      text: MenuBarCalendarStrings, locale: Locale) -> String {
        let time = timeText(label, text: text, locale: locale)
        guard style == .titleAndTime else { return time }
        // With a second title beside it, each gets a share of the room one
        // title has, so the item does not double in width.
        let share = label.then == nil ? titleLength : max(6, (titleLength * 3) / 5)
        var result = truncated(displayTitle(label.event, untitled: text.untitled), limit: share) + " · " + time
        if let then = label.then {
            result += " → " + truncated(displayTitle(then, untitled: text.untitled), limit: max(6, titleLength - share))
        }
        if label.alsoOngoing > 0 { result += " +\(label.alsoOngoing)" }
        return result
    }

    /// Read out in full, whatever the style hides.
    static func accessibilityText(_ label: MenuBarCalendarLabel, text: MenuBarCalendarStrings,
                                  locale: Locale) -> String {
        var result = displayTitle(label.event, untitled: text.untitled) + ", " + timeText(label, text: text, locale: locale)
        if let then = label.then { result += ", " + String(format: text.then, displayTitle(then, untitled: text.untitled)) }
        return result
    }

    /// "9:30 – 10:45 AM" for a timed event, with the location after it when there is one.
    static func detailText(_ event: NotchCalendarEvent, allDay: String, locale: Locale,
                           calendar: Calendar = .current) -> String {
        var times: String
        if event.allDay {
            times = allDay
        } else {
            var style = Date.IntervalFormatStyle(date: .omitted, time: .shortened)
            style.locale = locale
            style.calendar = calendar
            style.timeZone = calendar.timeZone
            times = (event.start..<event.end).formatted(style)
        }
        let location = event.location.trimmingCharacters(in: .whitespacesAndNewlines)
        if !location.isEmpty, meeting(in: location) == nil {
            times += " · " + (location.split(whereSeparator: \.isNewline).first.map(String.init) ?? location)
        }
        return times
    }

    /// A start or an all-day label for one agenda row: "11:00 AM", "All day".
    static func agendaTime(_ event: NotchCalendarEvent, allDay: String, locale: Locale,
                           calendar: Calendar = .current) -> String {
        guard !event.allDay else { return allDay }
        var style = Date.FormatStyle.dateTime.hour().minute()
        style.locale = locale
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return event.start.formatted(style)
    }

    // MARK: Agenda

    /// The rest of today and all of tomorrow, for the item's menu: events of
    /// a day that overlap it, all-day ones first, then by start.
    static func agenda(_ events: [NotchCalendarEvent], now: Date,
                       calendar: Calendar = .current) -> (today: [NotchCalendarEvent], tomorrow: [NotchCalendarEvent]) {
        let today = NotchCalendarSupport.events(events, on: now, calendar: calendar)
        let tomorrowDate = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        let tomorrow = NotchCalendarSupport.events(events, on: tomorrowDate, calendar: calendar)
        return (today, tomorrow)
    }

    /// The span the item reads: the start of today to the end of tomorrow,
    /// stretched when the lead time reaches further.
    static func readInterval(now: Date, leadTime: TimeInterval, calendar: Calendar = .current) -> DateInterval {
        let today = calendar.startOfDay(for: now)
        let dayAfter = calendar.date(byAdding: .day, value: 2, to: today) ?? now.addingTimeInterval(2 * 86_400)
        guard leadTime.isFinite else { return DateInterval(start: today, end: dayAfter) }
        return DateInterval(start: today, end: max(dayAfter, now.addingTimeInterval(leadTime + 60)))
    }

    // MARK: Video calls

    private static let meetingHosts: [(suffix: String, service: String)] = [
        ("zoom.us", "Zoom"), ("zoomgov.com", "Zoom"),
        ("meet.google.com", "Google Meet"),
        ("teams.microsoft.com", "Microsoft Teams"), ("teams.live.com", "Microsoft Teams"),
        ("webex.com", "Webex"),
        ("facetime.apple.com", "FaceTime"),
        ("whereby.com", "Whereby"),
        ("meet.jit.si", "Jitsi Meet"),
        ("chime.aws", "Amazon Chime"),
        ("gotomeeting.com", "GoTo Meeting"), ("meet.goto.com", "GoTo Meeting"),
        ("discord.gg", "Discord"), ("discord.com", "Discord"),
        ("slack.com", "Slack"),
    ]

    private static let linkDetector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    /// The first video call link in an event's own URL, then its location,
    /// then its notes. Only https links to a known call service count, so a
    /// shared document or a map link never becomes a Join button.
    static func meeting(url: URL? = nil, location: String = "", notes: String = "") -> MenuBarCalendarMeeting? {
        if let url, let found = meeting(url) { return found }
        return meeting(in: location) ?? meeting(in: notes)
    }

    static func meeting(in text: String) -> MenuBarCalendarMeeting? {
        guard !text.isEmpty, let linkDetector else { return nil }
        // Notes can be pages of pasted text; the link is near the top in practice.
        let scanned = String(text.prefix(20_000))
        let range = NSRange(scanned.startIndex..., in: scanned)
        for match in linkDetector.matches(in: scanned, range: range) {
            if let url = match.url, let found = meeting(url) { return found }
        }
        return nil
    }

    static func meeting(_ url: URL) -> MenuBarCalendarMeeting? {
        guard url.scheme?.lowercased() == "https", let host = url.host?.lowercased() else { return nil }
        for entry in meetingHosts where host == entry.suffix || host.hasSuffix("." + entry.suffix) {
            // Slack and Discord links are mostly messages; only their call links count.
            if entry.service == "Slack", !url.path.contains("/huddle") { continue }
            if entry.service == "Discord", host == "discord.com", !url.path.hasPrefix("/channels") { continue }
            // A Zoom or Teams home page is not a meeting.
            if url.path.isEmpty || url.path == "/" { continue }
            return MenuBarCalendarMeeting(url: url, service: entry.service)
        }
        return nil
    }
}
