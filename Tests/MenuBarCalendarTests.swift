// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The menu bar countdown: which event it names, what it says, when it
/// redraws, the call links it offers, and how it sits in the catalog.
enum MenuBarCalendarTests {
    private static var utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }()

    private static let english = MenuBarCalendarStrings.localized(.enUS)
    private static let locale = Locale(identifier: "en_US")

    /// Wednesday, Dec 2 2026, at the given UTC time.
    private static func at(_ hour: Int, _ minute: Int = 0, _ second: Int = 0, day: Int = 2) -> Date {
        utc.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute, second: second))!
    }

    private static func event(_ title: String, _ start: Date, _ end: Date, allDay: Bool = false,
                              location: String = "", key: String? = nil,
                              meeting: MenuBarCalendarMeeting? = nil) -> NotchCalendarEvent {
        var event = NotchCalendarEvent(id: title + ":" + String(start.timeIntervalSinceReferenceDate),
                                       title: title, calendar: "Classes", start: start, end: end,
                                       allDay: allDay, location: location)
        event.countdownKey = key ?? title
        event.meeting = meeting
        return event
    }

    private static func title(_ label: MenuBarCalendarLabel?, style: MenuBarCalendarStyle = .titleAndTime,
                              length: Int = 24) -> String? {
        label.map { MenuBarCalendarSupport.title($0, style: style, titleLength: length, text: english, locale: locale) }
    }

    static func run(_ suite: TestSuite) {
        suite.run("menu bar calendar: choosing the event") { choosing(suite) }
        suite.run("menu bar calendar: text") { text(suite) }
        suite.run("menu bar calendar: redraw schedule") { schedule(suite) }
        suite.run("menu bar calendar: next event any time") { always(suite) }
        suite.run("menu bar calendar: call links") { meetings(suite) }
        suite.run("menu bar calendar: agenda and reads") { agenda(suite) }
        suite.run("menu bar calendar: preferences") { preferences(suite) }
        suite.run("menu bar calendar: catalog") { catalog(suite) }
        suite.run("menu bar calendar: strings") { strings(suite) }
    }

    // MARK: Choosing

    private static func choosing(_ suite: TestSuite) {
        let lead: TimeInterval = 60 * 60
        let review = event("IDST In Class Review", at(9, 30), at(10, 45))
        let lecture = event("COMP 211 Lecture", at(11), at(11, 50))

        suite.expect(MenuBarCalendarSupport.label([], now: at(9), leadTime: lead) == nil,
                     "no events hides the item")
        suite.expect(MenuBarCalendarSupport.label([review], now: at(8, 29), leadTime: lead) == nil,
                     "a start further away than the lead time hides the item")
        let atLead = MenuBarCalendarSupport.label([review], now: at(8, 30), leadTime: lead)
        suite.expect(atLead?.kind == .upcoming && atLead?.minutes == 60,
                     "the countdown appears exactly the lead time before a start")
        let upcoming = MenuBarCalendarSupport.label([review], now: at(9, 15, 30), leadTime: lead)
        suite.expect(upcoming?.kind == .upcoming && upcoming?.minutes == 15 && upcoming?.event == review,
                     "14½ minutes before a start reads 15 minutes, rounded up")
        let oneMinute = MenuBarCalendarSupport.label([review], now: at(9, 29, 1), leadTime: lead)
        suite.expect(oneMinute?.kind == .upcoming && oneMinute?.minutes == 1,
                     "the last seconds before a start still read one minute, never zero")

        let starting = MenuBarCalendarSupport.label([review], now: at(9, 30), leadTime: lead)
        suite.expect(starting?.kind == .starting && starting?.minutes == 0, "the start itself reads now")
        suite.expect(MenuBarCalendarSupport.label([review], now: at(9, 30, 59), leadTime: lead)?.kind == .starting,
                     "now lasts for the first minute")
        let ongoing = MenuBarCalendarSupport.label([review], now: at(9, 31), leadTime: lead)
        suite.expect(ongoing?.kind == .ongoing && ongoing?.minutes == 74,
                     "after the first minute the time left shows")
        let early = MenuBarCalendarSupport.label([event("Seminar", at(9), at(12))], now: at(9, 5), leadTime: lead)
        suite.expect(early?.kind == .ongoing && early?.minutes == 175,
                     "time left shows for the whole event, not only its last hour (as Notion Calendar does)")
        suite.expect(MenuBarCalendarSupport.label([review], now: at(10, 45), leadTime: lead) == nil,
                     "the item hides the moment an event ends with nothing after it")

        // All-day and skipped events never count.
        let holiday = event("Last day of classes", at(0), at(0, day: 3), allDay: true)
        suite.expect(MenuBarCalendarSupport.label([holiday], now: at(9), leadTime: lead) == nil,
                     "an all-day event never shows")
        suite.expect(MenuBarCalendarSupport.label([holiday, review], now: at(9), leadTime: lead)?.event == review,
                     "an all-day event never hides a timed one")
        let skipped = MenuBarCalendarSupport.label([review, lecture], now: at(10, 15), leadTime: lead,
                                                   skipped: ["IDST In Class Review"])
        suite.expect(skipped?.event == lecture && skipped?.kind == .upcoming,
                     "a skipped event gives way to the next one")
        suite.expect(MenuBarCalendarSupport.label([review], now: at(10), leadTime: lead,
                                                  skipped: ["IDST In Class Review"]) == nil,
                     "skipping the only event hides the item")
        var keyless = review
        keyless.countdownKey = ""
        suite.expect(MenuBarCalendarSupport.label([keyless], now: at(10), leadTime: lead, skipped: [""]) != nil,
                     "an event without a key can never be skipped by accident")

        // Back to back: the event under way names the one after it.
        let backToBack = MenuBarCalendarSupport.label([review, event("COMP 211", at(10, 45), at(11, 35))],
                                                      now: at(10, 41), leadTime: lead)
        suite.expect(backToBack?.event == review && backToBack?.kind == .ongoing
                     && backToBack?.minutes == 4 && backToBack?.then?.title == "COMP 211",
                     "four minutes before the end, the next event right after is named too")
        suite.expect(MenuBarCalendarSupport.label([review, event("COMP 211", at(10, 45), at(11, 35))],
                                                  now: at(10, 30), leadTime: lead)?.then == nil,
                     "with more than ten minutes left, only the event under way shows")
        suite.expect(MenuBarCalendarSupport.label([review, event("Later", at(11, 0), at(11, 30))],
                                                  now: at(10, 41), leadTime: lead)?.then == nil,
                     "an event fifteen minutes after the end is not back to back")

        // A short meeting inside a long block takes over just before it starts.
        let block = event("Study block", at(9), at(17))
        let call = event("Advisor 1:1", at(14), at(14, 30))
        suite.expect(MenuBarCalendarSupport.label([block, call], now: at(13, 50), leadTime: lead)?.event == block,
                     "ten minutes before a meeting inside a long block, the block still shows")
        let interrupt = MenuBarCalendarSupport.label([block, call], now: at(13, 56), leadTime: lead)
        suite.expect(interrupt?.event == call && interrupt?.kind == .upcoming && interrupt?.minutes == 4,
                     "five minutes before, the meeting takes the label")
        let inside = MenuBarCalendarSupport.label([block, call], now: at(14, 10), leadTime: lead)
        suite.expect(inside?.event == call && inside?.kind == .ongoing && inside?.alsoOngoing == 1,
                     "during the meeting, it shows first since it ends first, with +1 for the block")
        suite.expect(MenuBarCalendarSupport.label([block, call], now: at(14, 31), leadTime: lead)?.event == block,
                     "after the meeting the block comes back")

        // Bad data never crashes or shows.
        let backwards = event("Broken", at(12), at(11))
        suite.expect(MenuBarCalendarSupport.label([backwards], now: at(11, 30), leadTime: lead) == nil,
                     "an event ending before it starts is ignored")
        suite.expect(MenuBarCalendarSupport.minutes(until: at(9, 1, 1), now: at(9)) == 2
                     && MenuBarCalendarSupport.minutes(until: at(9, 1), now: at(9)) == 1
                     && MenuBarCalendarSupport.minutes(until: at(9), now: at(9)) == 0
                     && MenuBarCalendarSupport.minutes(until: at(8), now: at(9)) == 0,
                     "minutes round up and never go negative")
    }

    // MARK: Text

    private static func text(_ suite: TestSuite) {
        let lead: TimeInterval = 60 * 60
        let review = event("IDST In Class Review", at(9, 30), at(10, 45))
        suite.expect(title(MenuBarCalendarSupport.label([review], now: at(10, 19), leadTime: lead))
                     == "IDST In Class Review · 26m left",
                     "matches the reference: title, a middle dot, minutes left")
        suite.expect(title(MenuBarCalendarSupport.label([review], now: at(9, 16), leadTime: lead))
                     == "IDST In Class Review · in 14m", "a start reads in 14m")
        suite.expect(title(MenuBarCalendarSupport.label([review], now: at(9, 30), leadTime: lead))
                     == "IDST In Class Review · now", "the first minute reads now")
        let long = event("Seminar", at(9), at(12))
        suite.expect(title(MenuBarCalendarSupport.label([long], now: at(10, 55), leadTime: lead))
                     == "Seminar · 1h 5m left", "over an hour reads hours and minutes")
        suite.expect(title(MenuBarCalendarSupport.label([long], now: at(10), leadTime: lead))
                     == "Seminar · 2h left", "a whole number of hours drops the minutes")
        suite.expect(title(MenuBarCalendarSupport.label([review], now: at(10, 19), leadTime: lead), style: .timeOnly)
                     == "26m left", "the time-only style drops the title")

        let longTitle = event("Interdisciplinary Studies In Class Review Session", at(9, 30), at(10, 45))
        let cut = title(MenuBarCalendarSupport.label([longTitle], now: at(10, 19), leadTime: lead), length: 18)
        suite.expect(cut == "Interdisciplinary… · 26m left", "a long title is cut with an ellipsis: \(cut ?? "nil")")
        suite.expect(MenuBarCalendarSupport.truncated("  Lab  ", limit: 24) == "Lab",
                     "surrounding spaces never count against the limit")
        suite.expect(MenuBarCalendarSupport.truncated("👩‍💻👩‍💻👩‍💻👩‍💻", limit: 3) == "👩‍💻👩‍💻…",
                     "titles are cut by character, never inside an emoji")

        let untitled = event("   ", at(9, 30), at(10, 45))
        suite.expect(title(MenuBarCalendarSupport.label([untitled], now: at(10, 19), leadTime: lead))
                     == "Untitled event · 26m left", "a blank title reads Untitled event")

        let pair = MenuBarCalendarSupport.label([review, event("COMP 211 Lecture", at(10, 45), at(11, 35))],
                                                now: at(10, 41), leadTime: lead)
        let pairTitle = title(pair) ?? ""
        suite.expect(pairTitle.hasPrefix("IDST In Class") && pairTitle.contains(" · 4m left → COMP"),
                     "back to back shows both titles with an arrow: \(pairTitle)")
        suite.expect(pairTitle.count <= 24 + " · 4m left → ".count + 1,
                     "two titles share the room of one, so the item does not double in width: \(pairTitle)")
        let block = event("Study block", at(9), at(17))
        let call = event("Advisor 1:1", at(14), at(14, 30))
        suite.expect(title(MenuBarCalendarSupport.label([block, call], now: at(14, 10), leadTime: lead))
                     == "Advisor 1:1 · 20m left +1", "overlapping events add a count")

        if let label = MenuBarCalendarSupport.label([review, event("COMP 211", at(10, 45), at(11, 35))],
                                                    now: at(10, 41), leadTime: lead) {
            suite.expect(MenuBarCalendarSupport.accessibilityText(label, text: english, locale: locale)
                         == "IDST In Class Review, 4m left, then COMP 211",
                         "VoiceOver hears both full titles, whatever the style hides")
        }

        let detail = MenuBarCalendarSupport.detailText(event("Review", at(9, 30), at(10, 45), location: "Greenlaw 101"),
                                                       allDay: english.allDay, locale: locale, calendar: utc)
        suite.expect(detail.contains("9:30") && detail.contains("10:45") && detail.hasSuffix(" · Greenlaw 101"),
                     "the menu's detail line has the times and the place: \(detail)")
        let zoomDetail = MenuBarCalendarSupport.detailText(
            event("Call", at(9, 30), at(10), location: "https://us02web.zoom.us/j/123456"),
            allDay: english.allDay, locale: locale, calendar: utc)
        suite.expect(!zoomDetail.contains("zoom"), "a call link in the location is not repeated as a place")
        suite.expect(MenuBarCalendarSupport.detailText(event("Break", at(0), at(0, day: 3), allDay: true),
                                                       allDay: english.allDay, locale: locale, calendar: utc) == "All day",
                     "an all-day event reads All day")
        let multiline = MenuBarCalendarSupport.detailText(
            event("Review", at(9, 30), at(10, 45), location: "Greenlaw 101\nChapel Hill, NC"),
            allDay: english.allDay, locale: locale, calendar: utc)
        suite.expect(multiline.hasSuffix("Greenlaw 101"), "only the first line of an address is shown")

        // Other languages keep the number and its unit together.
        let german = MenuBarCalendarStrings.localized(.de)
        if let label = MenuBarCalendarSupport.label([review], now: at(10, 19), leadTime: lead) {
            let text = MenuBarCalendarSupport.timeText(label, text: german, locale: Locale(identifier: "de_DE"))
            suite.expect(text.hasPrefix("noch 26") && text.lowercased().contains("min"), "German reads noch 26min: \(text)")
        }
    }

    // MARK: Schedule

    private static func schedule(_ suite: TestSuite) {
        let lead: TimeInterval = 60 * 60
        let day = [
            event("Gym", at(7, 30), at(8, 30)),
            event("IDST In Class Review", at(9, 30), at(10, 45)),
            event("COMP 211 Lecture", at(10, 45), at(11, 35)),
            event("Study block", at(13), at(17)),
            event("Advisor 1:1", at(14), at(14, 30)),
            event("Office Hours", at(14, 15, 20), at(15, 5, 40)),
            event("Holiday", at(0), at(0, day: 3), allDay: true),
        ]

        let now = at(10, 19, 20)
        let label = MenuBarCalendarSupport.label(day, now: now, leadTime: lead)
        let next = MenuBarCalendarSupport.nextUpdate(day, now: now, leadTime: lead, label: label)
        suite.expect(next == at(10, 20, 0), "while counting, the next redraw is the next minute rollover")
        let idle = MenuBarCalendarSupport.nextUpdate([], now: now, leadTime: lead, label: nil)
        suite.expect(idle == now.addingTimeInterval(15 * 60), "with nothing to show it checks back in 15 minutes")
        let beforeLead = MenuBarCalendarSupport.nextUpdate([day[3]], now: at(11, 55), leadTime: lead, label: nil)
        suite.expect(beforeLead == at(12), "an idle item wakes exactly when the next lead time opens")

        // Walking the whole day by the schedule, the label never changes
        // between two redraws: nothing on screen is ever stale.
        var cursor = at(6)
        var redraws = 0
        var stale: [String] = []
        while cursor < at(18), redraws < 2_000 {
            let shown = MenuBarCalendarSupport.label(day, now: cursor, leadTime: lead)
            let following = MenuBarCalendarSupport.nextUpdate(day, now: cursor, leadTime: lead, label: shown)
            if following <= cursor { stale.append("no progress at \(cursor)"); break }
            var probe = cursor.addingTimeInterval(7)
            while probe < following {
                let expected = title(shown)
                let actual = title(MenuBarCalendarSupport.label(day, now: probe, leadTime: lead))
                if expected != actual, stale.count < 5 {
                    stale.append("\(probe): showed \(expected ?? "nothing") but should be \(actual ?? "nothing")")
                }
                probe.addTimeInterval(7)
            }
            cursor = following
            redraws += 1
        }
        suite.expect(stale.isEmpty, "the label is redrawn every time it changes: \(stale)")
        suite.expect(redraws > 100 && redraws < 1_000,
                     "a day of events takes a few hundred redraws, not one a second: \(redraws)")
    }

    // MARK: Always

    private static func always(_ suite: TestSuite) {
        let astro = event("ASTRO101 Extra Credit", at(11), at(12))
        let label = MenuBarCalendarSupport.label([astro], now: at(7), leadTime: .infinity)
        suite.expect(title(label, length: 32) == "ASTRO101 Extra Credit · in 4h",
                     "with nothing under way, the next event shows hours ahead: \(title(label, length: 32) ?? "nil")")
        suite.expect(title(MenuBarCalendarSupport.label([astro], now: at(7, 20), leadTime: .infinity), length: 32)
                     == "ASTRO101 Extra Credit · in 4h", "3h 40m rounds to the nearest hour")
        suite.expect(title(MenuBarCalendarSupport.label([astro], now: at(7, 31), leadTime: .infinity), length: 32)
                     == "ASTRO101 Extra Credit · in 3h", "3h 29m rounds down to 3h")
        suite.expect(title(MenuBarCalendarSupport.label([astro], now: at(9, 40), leadTime: .infinity), length: 32)
                     == "ASTRO101 Extra Credit · in 1h", "1h 20m reads 1h")
        suite.expect(title(MenuBarCalendarSupport.label([astro], now: at(10, 1), leadTime: .infinity), length: 32)
                     == "ASTRO101 Extra Credit · in 59m", "the last hour counts minutes")
        suite.expect(title(MenuBarCalendarSupport.label([astro], now: at(10), leadTime: .infinity), length: 32)
                     == "ASTRO101 Extra Credit · in 1h", "exactly an hour reads 1h")
        let tomorrow = event("ASTRO101 Extra Credit", at(11, day: 3), at(12, day: 3))
        suite.expect(title(MenuBarCalendarSupport.label([tomorrow], now: at(20, 29), leadTime: .infinity), length: 32)
                     == "ASTRO101 Extra Credit · in 15h", "tonight, tomorrow morning's event shows in hours")
        let dayAfter = event("Midterm", at(10, day: 4), at(11, day: 4))
        suite.expect(title(MenuBarCalendarSupport.label([dayAfter], now: at(7), leadTime: .infinity))
                     == "Midterm · in 2d 3h", "over a day reads days and hours")
        let review = event("IDST In Class Review", at(9, 30), at(10, 45))
        suite.expect(title(MenuBarCalendarSupport.label([review, astro], now: at(10, 19), leadTime: .infinity))
                     == "IDST In Class Review · 26m left",
                     "while an event is under way it still shows its exact time left, not the next event")
        let long = event("Seminar", at(9), at(12))
        suite.expect(title(MenuBarCalendarSupport.label([long], now: at(10, 55), leadTime: .infinity))
                     == "Seminar · 1h 5m left", "time left keeps its minutes past an hour")
        suite.expect(title(MenuBarCalendarSupport.label([review], now: at(10, 45), leadTime: .infinity)) == nil,
                     "with nothing left at all, the item still hides")
        suite.expect(MenuBarCalendarSupport.label([event("Holiday", at(0), at(0, day: 3), allDay: true)],
                                                  now: at(7), leadTime: .infinity) == nil,
                     "an all-day event is never the next event")
        let interval = MenuBarCalendarSupport.readInterval(now: at(7), leadTime: .infinity, calendar: utc)
        suite.expect(interval.start == at(0) && interval.end == at(0, day: 4),
                     "Always reads today and tomorrow, not forever")

        // The whole day again, now with Always: nothing on screen is ever stale.
        let day = [event("Gym", at(7, 30), at(8, 30)), review, astro,
                   event("Office Hours", at(14, 15, 20), at(15, 5, 40))]
        var cursor = at(5)
        var stale: [String] = []
        var redraws = 0
        while cursor < at(16), redraws < 3_000 {
            let shown = MenuBarCalendarSupport.label(day, now: cursor, leadTime: .infinity)
            let following = MenuBarCalendarSupport.nextUpdate(day, now: cursor, leadTime: .infinity, label: shown)
            if following <= cursor { stale.append("no progress at \(cursor)"); break }
            var probe = cursor.addingTimeInterval(11)
            while probe < following {
                let actual = title(MenuBarCalendarSupport.label(day, now: probe, leadTime: .infinity))
                if title(shown) != actual, stale.count < 5 {
                    stale.append("\(probe): showed \(title(shown) ?? "nothing") but should be \(actual ?? "nothing")")
                }
                probe.addTimeInterval(11)
            }
            cursor = following
            redraws += 1
        }
        suite.expect(stale.isEmpty, "with Always on, the label is redrawn every time it changes: \(stale)")
    }

    // MARK: Calls

    private static func meetings(_ suite: TestSuite) {
        let zoom = MenuBarCalendarSupport.meeting(location: "https://us02web.zoom.us/j/8123456789?pwd=abc")
        suite.expect(zoom?.service == "Zoom" && zoom?.url.host == "us02web.zoom.us",
                     "a Zoom link in the location is found, subdomain included")
        let meet = MenuBarCalendarSupport.meeting(notes: "Agenda:\n1. Review\nJoin: https://meet.google.com/abc-defg-hij\nThanks")
        suite.expect(meet?.service == "Google Meet", "a Meet link inside the notes is found")
        let teams = MenuBarCalendarSupport.meeting(
            url: URL(string: "https://teams.microsoft.com/l/meetup-join/19%3ameeting_abc"))
        suite.expect(teams?.service == "Microsoft Teams", "the event's own URL counts")
        suite.expect(MenuBarCalendarSupport.meeting(url: URL(string: "https://example.com/doc"),
                                                    location: "https://zoom.us/j/1")?.service == "Zoom",
                     "a non-call event URL falls through to the location")
        suite.expect(MenuBarCalendarSupport.meeting(location: "Greenlaw 101, Chapel Hill") == nil,
                     "a plain address is not a call")
        suite.expect(MenuBarCalendarSupport.meeting(notes: "Slides: https://docs.google.com/presentation/d/1") == nil,
                     "a shared document is not a call")
        suite.expect(MenuBarCalendarSupport.meeting(location: "http://zoom.us/j/123") == nil,
                     "only https links become a Join button")
        suite.expect(MenuBarCalendarSupport.meeting(location: "https://zoom.us/") == nil,
                     "a service's home page is not a meeting")
        suite.expect(MenuBarCalendarSupport.meeting(location: "https://notzoom.us/j/1") == nil
                     && MenuBarCalendarSupport.meeting(location: "https://zoom.us.evil.example/j/1") == nil,
                     "look-alike hosts are not trusted")
        suite.expect(MenuBarCalendarSupport.meeting(notes: "https://acme.slack.com/archives/C123") == nil
                     && MenuBarCalendarSupport.meeting(notes: "https://app.slack.com/huddle/T1/C2")?.service == "Slack",
                     "Slack counts only for huddles")
        let first = MenuBarCalendarSupport.meeting(notes: "Backup https://meet.google.com/x-y-z or https://zoom.us/j/9")
        suite.expect(first?.service == "Google Meet", "the first call link in the text wins")
        let huge = String(repeating: "filler text ", count: 5_000) + "https://zoom.us/j/1"
        suite.expect(MenuBarCalendarSupport.meeting(notes: huge) == nil,
                     "only the start of very long notes is scanned")
    }

    // MARK: Agenda

    private static func agenda(_ suite: TestSuite) {
        let now = at(10)
        let events = [
            event("Tomorrow lecture", at(9, 30, day: 3), at(10, 45, day: 3)),
            event("Late lab", at(16), at(18)),
            event("Gym", at(7, 30), at(8, 30)),
            event("Last day of classes", at(0), at(0, day: 3), allDay: true),
            event("Next week", at(9, day: 9), at(10, day: 9)),
        ]
        let agenda = MenuBarCalendarSupport.agenda(events, now: now, calendar: utc)
        suite.expect(agenda.today.map(\.title) == ["Last day of classes", "Gym", "Late lab"],
                     "today lists all-day events first, then by start, past ones included")
        suite.expect(agenda.tomorrow.map(\.title) == ["Tomorrow lecture"], "tomorrow is listed on its own")

        let interval = MenuBarCalendarSupport.readInterval(now: now, leadTime: 60 * 60, calendar: utc)
        suite.expect(interval.start == at(0) && interval.end == at(0, day: 4),
                     "the read covers today and tomorrow, for the agenda")
        let longLead = MenuBarCalendarSupport.readInterval(now: at(23, 30), leadTime: 12 * 60 * 60, calendar: utc)
        suite.expect(longLead.end >= at(23, 30).addingTimeInterval(12 * 60 * 60),
                     "a long lead time stretches the read so no start inside it is missed")
    }

    // MARK: Preferences

    private static func preferences(_ suite: TestSuite) {
        let name = "com.vorssaint.tests.menubar-calendar.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: name) else {
            suite.expect(false, "test defaults suite could not be created")
            return
        }
        defer { defaults.removePersistentDomain(forName: name) }
        for (key, value) in Defaults.registeredDefaults where key.hasPrefix("menuBarCalendar") {
            defaults.set(value, forKey: key)
        }
        for (key, value) in AppFeature.availabilityDefaults { defaults.set(value, forKey: key) }

        suite.expect(!MenuBarCalendarSupport.isEnabled(in: defaults), "the countdown ships off and uninstalled")
        defaults.set(true, forKey: DefaultsKey.menuBarCalendarEnabled)
        suite.expect(!MenuBarCalendarSupport.isEnabled(in: defaults), "its switch does nothing while uninstalled")
        defaults.set(true, forKey: AppFeature.menuBarCalendar.availabilityKey)
        suite.expect(MenuBarCalendarSupport.isEnabled(in: defaults), "installed and switched on, it runs")
        defaults.set(false, forKey: DefaultsKey.notchEnabled)
        defaults.set(false, forKey: AppFeature.notch.availabilityKey)
        defaults.set(false, forKey: AppFeature.notchCalendar.availabilityKey)
        suite.expect(MenuBarCalendarSupport.isEnabled(in: defaults),
                     "it works without the Dynamic Island or its calendar")
        defaults.set(false, forKey: DefaultsKey.menuBarCalendarEnabled)
        suite.expect(!MenuBarCalendarSupport.isEnabled(in: defaults), "its own switch turns it off")

        suite.expect(MenuBarCalendarSupport.leadTime(in: defaults) == .infinity,
                     "by default the next event shows however far off it is")
        defaults.set(60, forKey: DefaultsKey.menuBarCalendarLead)
        suite.expect(MenuBarCalendarSupport.leadTime(in: defaults) == 60 * 60, "an hour's lead is kept")
        defaults.set(5_000, forKey: DefaultsKey.menuBarCalendarLead)
        suite.expect(MenuBarCalendarSupport.leadTime(in: defaults) == 720 * 60, "a stored lead is held to 12 hours")
        defaults.set(-3, forKey: DefaultsKey.menuBarCalendarLead)
        suite.expect(MenuBarCalendarSupport.leadTime(in: defaults) == 5 * 60, "and to at least 5 minutes")
        suite.expect(MenuBarCalendarSupport.titleLength(in: defaults) == 16, "titles start at 16 characters")
        defaults.set(1, forKey: DefaultsKey.menuBarCalendarTitleLength)
        suite.expect(MenuBarCalendarSupport.titleLength(in: defaults) == 6, "a stored length is held in range")
        suite.expect(MenuBarCalendarSupport.style(in: defaults) == .titleAndTime, "the title shows by default")
        defaults.set("garbage", forKey: DefaultsKey.menuBarCalendarStyle)
        suite.expect(MenuBarCalendarSupport.style(in: defaults) == .titleAndTime, "an unknown style falls back")
        defaults.set("timeOnly", forKey: DefaultsKey.menuBarCalendarStyle)
        suite.expect(MenuBarCalendarSupport.style(in: defaults) == .timeOnly, "the time-only style is kept")
        suite.expect(MenuBarCalendarSupport.leadPresets.allSatisfy {
                         $0 == MenuBarCalendarSupport.alwaysLead || MenuBarCalendarSupport.leadRange.contains($0) }
                     && MenuBarCalendarSupport.leadMinutes(MenuBarCalendarSupport.alwaysLead) == MenuBarCalendarSupport.alwaysLead
                     && MenuBarCalendarSupport.titleLengthPresets.allSatisfy(MenuBarCalendarSupport.titleLengthRange.contains),
                     "every preset offered in Settings is inside its range")

        // Skipping keeps only identifiers and ends with the event.
        let review = event("IDST In Class Review", at(9, 30), at(10, 45), key: "abc@123")
        MenuBarCalendarSupport.skip(review, in: defaults)
        suite.expect(MenuBarCalendarSupport.skipped(in: defaults) == ["abc@123": at(10, 45)],
                     "a skip stores the event's key and end, never its title")
        var keyless = review
        keyless.countdownKey = ""
        MenuBarCalendarSupport.skip(keyless, in: defaults)
        suite.expect(MenuBarCalendarSupport.skipped(in: defaults).count == 1, "an event without a key is not stored")
        let pruned = NotchCalendarSupport.refreshedChoices(MenuBarCalendarSupport.skipped(in: defaults),
                                                           events: [], now: at(11))
        MenuBarCalendarSupport.storeSkipped(pruned ?? [:], in: defaults)
        suite.expect(defaults.object(forKey: DefaultsKey.menuBarCalendarSkipped) == nil,
                     "a skip is forgotten once its event is over, leaving no key behind")

        let exported = SettingsBackupSupport.exportKeys()
        suite.expect(exported.isSuperset(of: [DefaultsKey.menuBarCalendarEnabled, DefaultsKey.menuBarCalendarStyle,
                                              DefaultsKey.menuBarCalendarTitleLength, DefaultsKey.menuBarCalendarLead,
                                              AppFeature.menuBarCalendar.availabilityKey]),
                     "the countdown's settings travel in backups")
        suite.expect(!exported.contains(DefaultsKey.menuBarCalendarSkipped),
                     "skipped events are this Mac's state and stay out of backups")
    }

    // MARK: Catalog

    private static func catalog(_ suite: TestSuite) {
        let feature = AppFeature.menuBarCalendar
        suite.expect(feature.group == .tools && !feature.installedByDefault,
                     "it is an opt-in tool, so an update never adds an item to the menu bar")
        suite.expect(feature.permissions == [.calendar] && feature.enabledKeys == [DefaultsKey.menuBarCalendarEnabled],
                     "it needs only calendar access, and its switch is what engages it")
        let destination = feature.settingsDestination
        suite.expect(destination.page == .quickTools && destination.sectionAnchor == .menuBarCalendar,
                     "the hub opens its section on the Quick Tools page")
        suite.expect(FeatureVisibilitySupport.features(for: .quickTools).contains(feature),
                     "it keeps the Quick Tools page visible on its own")

        let on: Set<String> = [DefaultsKey.menuBarCalendarEnabled]
        let users = AppFeature.activeFeatures(using: .calendar,
                                              isAvailable: { $0 == .menuBarCalendar },
                                              boolFor: { on.contains($0) }, stringFor: { _ in nil })
        suite.expect(users == [.menuBarCalendar], "while on, the permissions portal lists it as using Calendar")
        let off = AppFeature.activeFeatures(using: .calendar, isAvailable: { $0 == .menuBarCalendar },
                                            boolFor: { _ in false }, stringFor: { _ in nil })
        suite.expect(off.isEmpty, "while switched off, it is not counted as using Calendar")
    }

    // MARK: Strings

    private static func strings(_ suite: TestSuite) {
        for language in AppLanguage.allCases {
            let text = MenuBarCalendarStrings.localized(language)
            let all = Mirror(reflecting: text).children.compactMap { $0.value as? String }
            suite.expect(all.count == 25 && all.allSatisfy { !$0.trimmingCharacters(in: .whitespaces).isEmpty },
                         "\(language.rawValue): every string is filled in")
            for (name, value) in [("startsIn", text.startsIn), ("timeLeft", text.timeLeft),
                                  ("then", text.then), ("join", text.join)] {
                suite.expect(value.components(separatedBy: "%@").count == 2 && !value.contains("%d"),
                             "\(language.rawValue).\(name) has exactly one %@")
            }
            suite.expect(text.characters.components(separatedBy: "%d").count == 2 && !text.characters.contains("%@"),
                         "\(language.rawValue).characters has exactly one %d")
            suite.expect(!String(format: text.timeLeft, "26m").contains("%"),
                         "\(language.rawValue): formatting leaves no placeholder behind")
        }
        suite.expect(Set(AppLanguage.allCases.map { MenuBarCalendarStrings.localized($0).title }).count > 10,
                     "titles are translated, not copied from English")
    }
}
