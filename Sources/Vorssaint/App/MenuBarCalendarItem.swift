// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import EventKit

/// The menu bar countdown: one status item of its own, beside the clock or
/// wherever it is dragged, showing the event under way or the next one due.
/// It reads Calendar with a reader of its own, so the island locking,
/// sleeping or being uninstalled never empties it, and it keeps no event
/// text: only the identifiers of events left out from the menu.
///
/// What it says is decided by `MenuBarCalendarSupport.label`; this class only
/// reads, redraws at the moments that function names, and builds the menu.
final class MenuBarCalendarItem: NSObject, NSMenuDelegate {
    static let shared = MenuBarCalendarItem()

    private static let autosaveName = "VorssaintMenuBarCalendar"
    /// A fresh read at least this often, besides the changes Calendar announces.
    private static let rereadInterval: TimeInterval = 15 * 60

    private var statusItem: NSStatusItem?
    private var reader: NotchCalendarReader?
    private var events: [NotchCalendarEvent] = []
    private var label: MenuBarCalendarLabel?
    private var readTask: Task<Void, Never>?
    private var generation = UUID()
    private var renderTimer: Timer?
    private var readTimer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var workspaceObservers: [NSObjectProtocol] = []
    private var permissionSubscription: AnyCancellable?
    private var defaultsObserver: NSObjectProtocol?
    private var syncScheduled = false

    private var leadTime = MenuBarCalendarSupport.leadTime()
    private var excluded = Set<String>()
    private var skipped = Set<String>()

    private override init() {
        super.init()
        // Settings, the calendar list and the skipped events all live in
        // defaults. A burst of writes, the item's own remembered position
        // included, is answered once on the next turn of the run loop.
        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
                self?.scheduleSync()
        }
    }

    private var isRunning: Bool { reader != nil }

    private func scheduleSync() {
        guard !syncScheduled else { return }
        syncScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.syncScheduled = false
            self.syncWithPreferences()
        }
    }

    // MARK: - Lifecycle

    func syncWithPreferences() {
        guard MenuBarCalendarSupport.isEnabled() else { stop(); return }
        let leadTime = MenuBarCalendarSupport.leadTime()
        let excluded = NotchCalendarSupport.excludedCalendars()
        let skipped = Set(MenuBarCalendarSupport.skipped().keys)
        guard isRunning else {
            self.leadTime = leadTime
            self.excluded = excluded
            self.skipped = skipped
            start()
            return
        }
        let needsRead = leadTime != self.leadTime || excluded != self.excluded
        self.leadTime = leadTime
        self.excluded = excluded
        self.skipped = skipped
        if needsRead { read() } else { render() }
    }

    private func start() {
        reader = NotchCalendarReader()
        for name in [Notification.Name.EKEventStoreChanged, .NSSystemClockDidChange,
                     .NSSystemTimeZoneDidChange, .NSCalendarDayChanged] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) {
                [weak self] _ in self?.read()
            })
        }
        let workspace = NSWorkspace.shared.notificationCenter
        workspaceObservers.append(workspace.addObserver(forName: NSWorkspace.didWakeNotification,
                                                        object: nil, queue: .main) { [weak self] _ in
            self?.read()
        })
        permissionSubscription = Permissions.shared.$calendarAccess.removeDuplicates().dropFirst()
            .sink { [weak self] _ in DispatchQueue.main.async { self?.read() } }
        read()
    }

    func stop() {
        generation = UUID()
        readTask?.cancel(); readTask = nil
        renderTimer?.invalidate(); renderTimer = nil
        readTimer?.invalidate(); readTimer = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        workspaceObservers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        workspaceObservers.removeAll()
        permissionSubscription = nil
        reader = nil
        events = []
        label = nil
        removeStatusItem()
    }

    // MARK: - Reading

    private func read() {
        readTask?.cancel()
        readTimer?.invalidate(); readTimer = nil
        generation = UUID()
        guard let reader else { return }
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
            events = []
            render()
            return
        }
        let requested = generation
        let interval = MenuBarCalendarSupport.readInterval(now: Date(), leadTime: leadTime)
        let excluded = excluded
        readTask = Task { @MainActor [weak self] in
            let result = await reader.read(interval: interval, excluded: excluded)
            guard !Task.isCancelled, let self, self.generation == requested, self.isRunning else { return }
            self.events = NotchCalendarSupport.ordered(result)
            self.readTask = nil
            self.forgetFinishedSkips()
            self.render()
            let timer = Timer(timeInterval: Self.rereadInterval, target: self, selector: #selector(self.timedRead),
                              userInfo: nil, repeats: false)
            timer.tolerance = 30
            RunLoop.main.add(timer, forMode: .common)
            self.readTimer = timer
        }
    }

    @objc private func timedRead() { read() }
    @objc private func timedRender() { render() }

    /// A skipped event read again keeps its current end, so moving it does
    /// not bring it back; one that is over is forgotten.
    private func forgetFinishedSkips() {
        let stored = MenuBarCalendarSupport.skipped()
        guard !stored.isEmpty,
              let refreshed = NotchCalendarSupport.refreshedChoices(stored, events: events, now: Date()) else { return }
        MenuBarCalendarSupport.storeSkipped(refreshed)
        skipped = Set(refreshed.keys)
    }

    // MARK: - Drawing

    private func render() {
        renderTimer?.invalidate(); renderTimer = nil
        guard isRunning else { return }
        let now = Date()
        let label = MenuBarCalendarSupport.label(events, now: now, leadTime: leadTime, skipped: skipped)
        self.label = label
        draw(label)
        let fireAt = MenuBarCalendarSupport.nextUpdate(events, now: now, leadTime: leadTime, label: label)
        let timer = Timer(fireAt: fireAt, interval: 0, target: self, selector: #selector(timedRender),
                          userInfo: nil, repeats: false)
        // Minutes roll over on the second; a little slack lets macOS group wakeups.
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        renderTimer = timer
    }

    private func draw(_ label: MenuBarCalendarLabel?) {
        guard let label else {
            // Kept, only hidden: macOS does not reliably give a recreated
            // item back the place it was dragged to.
            if let statusItem, statusItem.isVisible { statusItem.isVisible = false }
            return
        }
        let item = statusItem ?? installStatusItem()
        if !item.isVisible { item.isVisible = true }
        guard let button = item.button else { return }
        let language = L10n.shared.language
        let text = MenuBarCalendarStrings.localized(language)
        let locale = language.formattingLocale()
        let title = MenuBarCalendarSupport.title(label, style: MenuBarCalendarSupport.style(),
                                                titleLength: MenuBarCalendarSupport.titleLength(),
                                                text: text, locale: locale)
        if button.title != title { button.title = title }
        let image = Self.leadingImage(for: label.event)
        if button.image?.accessibilityDescription != image.accessibilityDescription || button.image == nil {
            button.image = image
        }
        let accessibility = MenuBarCalendarSupport.accessibilityText(label, text: text, locale: locale)
        button.setAccessibilityLabel(accessibility)
        let tooltip = MenuBarCalendarSupport.displayTitle(label.event, untitled: text.untitled) + "\n"
            + MenuBarCalendarSupport.detailText(label.event, allDay: text.allDay, locale: locale)
        if button.toolTip != tooltip { button.toolTip = tooltip }
    }

    private func installStatusItem() -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = Self.autosaveName
        // Movable with ⌘-drag but not removable that way: the item hides
        // itself whenever nothing is due, and Settings turns it off.
        item.behavior = []
        // Registered before it is shown: showing it writes its remembered
        // position, and the defaults reply must find it already here.
        statusItem = item
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        item.menu = menu
        if let button = item.button {
            button.font = NSFont.menuBarFont(ofSize: 0)
            button.imagePosition = .imageLeading
            button.imageHugsTitle = true
            button.cell?.lineBreakMode = .byClipping
            button.cell?.usesSingleLineMode = true
        }
        item.isVisible = true
        return item
    }

    private func removeStatusItem() {
        guard let item = statusItem else { return }
        statusItem = nil
        NSStatusBar.system.removeStatusItem(item)
    }

    /// The calendar's color as a short rounded bar, or a camera for an event
    /// with a call to join. The description doubles as a cache key.
    private static func leadingImage(for event: NotchCalendarEvent) -> NSImage {
        if event.meeting != nil,
           let camera = NSImage(systemSymbolName: "video.fill", accessibilityDescription: "video") {
            camera.isTemplate = true
            return camera.withSymbolConfiguration(.init(pointSize: 11, weight: .medium)) ?? camera
        }
        let color = event.color.nsColor
        let image = NSImage(size: NSSize(width: 4, height: 14), flipped: false) { rect in
            color.setFill()
            NSBezierPath(roundedRect: rect, xRadius: 2, yRadius: 2).fill()
            return true
        }
        image.accessibilityDescription = "bar-\(event.color.red)-\(event.color.green)-\(event.color.blue)"
        return image
    }

    private static func dot(_ color: NotchCalendarColor, dimmed: Bool = false) -> NSImage {
        let fill = color.nsColor.withAlphaComponent(dimmed ? 0.45 : 1)
        return NSImage(size: NSSize(width: 8, height: 8), flipped: false) { rect in
            fill.setFill()
            NSBezierPath(ovalIn: rect).fill()
            return true
        }
    }

    // MARK: - Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        guard let label else { return }
        let language = L10n.shared.language
        let text = MenuBarCalendarStrings.localized(language)
        let locale = language.formattingLocale()
        let event = label.event
        let now = Date()

        let header = NSMenuItem(title: "", action: #selector(openEvent(_:)), keyEquivalent: "")
        header.target = self
        header.representedObject = event.id
        header.image = Self.dot(event.color)
        header.attributedTitle = NSAttributedString(
            string: MenuBarCalendarSupport.displayTitle(event, untitled: text.untitled),
            attributes: [.font: NSFont.menuFont(ofSize: 0).bold])
        menu.addItem(header)
        let detail = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        detail.isEnabled = false
        detail.attributedTitle = NSAttributedString(
            string: MenuBarCalendarSupport.detailText(event, allDay: text.allDay, locale: locale),
            attributes: [.font: NSFont.menuFont(ofSize: NSFont.smallSystemFontSize),
                         .foregroundColor: NSColor.secondaryLabelColor])
        menu.addItem(detail)
        menu.addItem(.separator())

        if let meeting = event.meeting {
            let join = NSMenuItem(title: meeting.service.map { String(format: text.join, $0) } ?? text.joinMeeting,
                                  action: #selector(joinMeeting(_:)), keyEquivalent: "j")
            join.target = self
            join.representedObject = meeting.url
            join.image = NSImage(systemSymbolName: "video.fill", accessibilityDescription: nil)
            menu.addItem(join)
            let copy = NSMenuItem(title: text.copyLink, action: #selector(copyMeetingLink(_:)), keyEquivalent: "")
            copy.target = self
            copy.representedObject = meeting.url
            copy.image = NSImage(systemSymbolName: "link", accessibilityDescription: nil)
            menu.addItem(copy)
        }
        let open = NSMenuItem(title: text.openInCalendar, action: #selector(openEvent(_:)), keyEquivalent: "o")
        open.target = self
        open.representedObject = event.id
        open.image = NSImage(systemSymbolName: "calendar", accessibilityDescription: nil)
        menu.addItem(open)

        let agenda = MenuBarCalendarSupport.agenda(events, now: now)
        for (heading, day) in [(text.today, agenda.today), (text.tomorrow, agenda.tomorrow)] where !day.isEmpty {
            menu.addItem(.separator())
            menu.addItem(.sectionHeader(title: heading))
            for entry in day { menu.addItem(agendaRow(entry, current: entry.id == event.id, now: now, text: text, locale: locale)) }
        }

        menu.addItem(.separator())
        let skip = NSMenuItem(title: text.skip, action: #selector(skipEvent(_:)), keyEquivalent: "")
        skip.target = self
        skip.representedObject = event.id
        skip.isEnabled = !event.countdownKey.isEmpty
        menu.addItem(skip)
        let settings = NSMenuItem(title: text.settings, action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
    }

    private func agendaRow(_ event: NotchCalendarEvent, current: Bool, now: Date,
                           text: MenuBarCalendarStrings, locale: Locale) -> NSMenuItem {
        let item = NSMenuItem(title: "", action: #selector(openEvent(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = event.id
        let past = !event.allDay && event.end <= now
        item.image = Self.dot(event.color, dimmed: past)
        let paragraph = NSMutableParagraphStyle()
        paragraph.tabStops = [NSTextTab(textAlignment: .right, location: 280)]
        let title = MenuBarCalendarSupport.truncated(MenuBarCalendarSupport.displayTitle(event, untitled: text.untitled),
                                                     limit: 34)
        let time = MenuBarCalendarSupport.agendaTime(event, allDay: text.allDay, locale: locale)
        let string = NSMutableAttributedString(string: title + "\t", attributes: [
            .font: current ? NSFont.menuFont(ofSize: 0).bold : NSFont.menuFont(ofSize: 0),
            .foregroundColor: past ? NSColor.secondaryLabelColor : NSColor.labelColor,
            .paragraphStyle: paragraph,
        ])
        string.append(NSAttributedString(string: time, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular),
            .foregroundColor: NSColor.secondaryLabelColor,
            .paragraphStyle: paragraph,
        ]))
        item.attributedTitle = string
        item.toolTip = MenuBarCalendarSupport.displayTitle(event, untitled: text.untitled)
        return item
    }

    private func event(for sender: NSMenuItem) -> NotchCalendarEvent? {
        guard let id = sender.representedObject as? String else { return nil }
        return events.first { $0.id == id }
    }

    @objc private func openEvent(_ sender: NSMenuItem) {
        if let event = event(for: sender), let url = NotchCalendarSupport.eventURL(event) {
            NSWorkspace.shared.open(url)
        } else if let calendar = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            NSWorkspace.shared.openApplication(at: calendar, configuration: .init())
        }
    }

    @objc private func joinMeeting(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        NSWorkspace.shared.open(url)
    }

    @objc private func copyMeetingLink(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
    }

    @objc private func skipEvent(_ sender: NSMenuItem) {
        guard let event = event(for: sender) else { return }
        MenuBarCalendarSupport.skip(event)
        skipped = Set(MenuBarCalendarSupport.skipped().keys)
        render()
    }

    @objc private func openSettings() {
        SettingsRouter.shared.request(FeatureSettingsDestination(.quickTools, sectionAnchor: .menuBarCalendar),
                                      targetFeature: .menuBarCalendar)
        (NSApp.delegate as? AppDelegate)?.openSettingsWindow()
    }
}

extension NotchCalendarColor {
    var nsColor: NSColor { NSColor(srgbRed: red, green: green, blue: blue, alpha: 1) }
}

private extension NSFont {
    var bold: NSFont { NSFontManager.shared.convert(self, toHaveTrait: .boldFontMask) }
}
